"""Plan or apply a device's pinned KernelSU/ReSukiSU modules and root-side settings."""

import argparse
import base64
import hashlib
import html
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from xml.sax.saxutils import escape
from zipfile import BadZipFile, ZipFile

import deploy


# Receipts live outside the module directories: Zygisk Next (and other modules that
# check their own files) flag any extra file as "Module files corrupted".
RECEIPTS = "/data/adb/infra-nixcfg"
MODULE_ID = re.compile(r"[A-Za-z][A-Za-z0-9._-]+")


def ksu(device, *args):
    return deploy.root_shell(device, "ksud", *args)


def modules(device):
    raw = ksu(device, "module", "list")
    try:
        listed = json.loads(raw or "[]")
    except json.JSONDecodeError as error:
        raise RuntimeError("ksud module list did not return JSON") from error
    if not isinstance(listed, list):
        raise RuntimeError("ksud module list did not return a module array")
    result = {}
    for entry in listed:
        module_id = entry.get("id")
        if not isinstance(module_id, str) or not MODULE_ID.fullmatch(module_id):
            raise RuntimeError(f"Invalid module ID from ksud: {module_id!r}")
        result[module_id] = entry
    return result


def receipt(device, module_id):
    path = f"{RECEIPTS}/{module_id}.sha256"
    output = deploy.root_shell(device, "sh", "-c", f"""
        if [ -f /data/adb/modules_update/{module_id}/module.prop ] || [ -f /data/adb/modules/{module_id}/module.prop ]; then
            if [ -f {path} ]; then cat {path}; fi
        fi
    """)
    return output.splitlines()[0] if output else None


def locate(device, module_id):
    # Staged installs land in modules_update; hot installs (KernelSU Next) go
    # straight to modules.
    return deploy.root_shell(device, "sh", "-c", f"""
        for d in /data/adb/modules_update/{module_id} /data/adb/modules/{module_id}; do
            if [ -f $d/module.prop ]; then echo $d; break; fi
        done
    """).strip()


def install(device, module_id, archive, digest):
    directory = device.shell("mktemp", "-d", "/data/local/tmp/ksu-ksu.XXXXXXXX")
    remote = directory + "/module.zip"
    try:
        device.adb("push", str(archive), remote)
        if device.shell("sha256sum", remote).split()[0] != digest:
            raise RuntimeError(f"{module_id}: transferred module checksum mismatch")
        print(ksu(device, "module", "install", remote), flush=True)
        if receipt(device, module_id) != digest:
            target = locate(device, module_id)
            if not target:
                raise RuntimeError(f"{module_id}: installed module not found")
            deploy.root_shell(device, "sh", "-c", f"mkdir -p {RECEIPTS} && printf '%s\\n' {digest} > {RECEIPTS}/{module_id}.sha256")
    finally:
        device.shell("rm", "-f", remote)
        device.shell("rmdir", directory)


def flag(value, default=False):
    if isinstance(value, str):
        return value.lower() == "true"
    return default if value is None else bool(value)


SHELLSCALED = "/data/adb/modules/shellscaled"
TAILSCALE = f"{SHELLSCALED}/bin/tailscale"
MAGIC_DNS_PREF = "/data/adb/shellscaled/magicdns-enabled"


def read_tailscale(path):
    config = json.loads(path.read_text())
    if (not isinstance(config, dict) or config.keys() != {"hostname", "magicDNS", "acceptRoutes"}
            or not isinstance(config["hostname"], str)
            or not re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", config["hostname"])
            or any(type(config[key]) is not bool for key in ("magicDNS", "acceptRoutes"))):
        raise ValueError("Invalid Shellscaled declaration")
    return config


def shellscaled_prefs(device):
    prefs = json.loads(deploy.root_shell(device, TAILSCALE, "debug", "prefs"))
    dns = deploy.root_shell(device, "sh", "-c", f"if [ -f {MAGIC_DNS_PREF} ]; then cat {MAGIC_DNS_PREF}; else echo absent; fi")
    # Upstream treats a legacy non-JSON marker as enabled, even if the file is empty.
    enabled = json.loads(dns)["enabled"] if dns.startswith("{") else dns != "absent"
    return {"hostname": prefs["Hostname"], "acceptRoutes": prefs["RouteAll"],
            "acceptDNS": prefs["CorpDNS"], "magicDNS": enabled}


def reconcile_tailscale(device, config, apply):
    module = modules(device).get("shellscaled", {})
    if (not module or flag(module.get("update")) or flag(module.get("remove"))
            or not flag(module.get("enabled"), not flag(module.get("disable")))):
        print("shellscaled preferences: waiting for enabled module (reboot if staged)")
        return 0 if apply else 3
    ready = deploy.root_shell(device, "sh", "-c",
                              f"if [ -x {TAILSCALE} ] && [ -S /data/adb/shellscaled/run/tailscaled.sock ]; then echo ready; fi")
    if ready != "ready":
        print("shellscaled preferences: daemon not ready; retry after activation or reboot")
        return 0 if apply else 3
    desired = {**config, "acceptDNS": False}
    current = shellscaled_prefs(device)
    if current == desired:
        print("shellscaled preferences: match")
        return 0
    print("shellscaled preferences: reconcile " + ", ".join(key for key in desired if current[key] != desired[key]))
    if not apply:
        return 3
    options = {"hostname": "hostname", "acceptRoutes": "accept-routes", "acceptDNS": "accept-dns"}
    args = [f"--{opt}={str(desired[key]).lower()}" for key, opt in options.items() if current[key] != desired[key]]
    if args:
        deploy.root_shell(device, TAILSCALE, "set", *args)
    if current["magicDNS"] != desired["magicDNS"]:
        request = {"action": "magicdns", "magicDNSEnabled": desired["magicDNS"]}
        payload = base64.b64encode(json.dumps(request).encode()).decode()
        result = json.loads(deploy.root_shell(device, f"{SHELLSCALED}/bin/shellscaled-web", "rpc", payload))
        if not result.get("ok"):
            raise RuntimeError("Shellscaled could not apply the MagicDNS preference")
    if shellscaled_prefs(device) != desired:
        raise RuntimeError("Shellscaled preferences did not match after apply")
    print("shellscaled preferences: verified")
    return 0


def needs_reflash(module):
    # jhc/rvmm modules rewrite their description when their bind mount cannot be restored.
    return str(module.get("description", "")).startswith("\u26a0\ufe0f Needs reflash")


def reconcile(device, declared, apply):
    installed = modules(device)
    pending = False
    for module_id, archive, digest, enabled in declared:
        current = installed.get(module_id, {})
        if enabled is None:
            present = bool(current) and not flag(current.get("remove"))
            print(f"{module_id}: {'uninstall' if present else 'absent'}")
            pending |= present
            if apply and present:
                ksu(device, "module", "uninstall", module_id)
                if not flag(modules(device).get(module_id, {"remove": True}).get("remove")):
                    raise RuntimeError(f"{module_id}: uninstall was not staged")
                print(f"{module_id}: uninstall staged, reboot required")
            continue
        current_digest = receipt(device, module_id) if archive is not None else None
        needs_install = archive is not None and (
            current_digest != digest or flag(current.get("remove")) or needs_reflash(current)
        )
        current_enabled = flag(current.get("enabled"), not flag(current.get("disable")))
        needs_toggle = bool(current) and enabled != current_enabled
        missing = module_id not in installed
        if missing and archive is None:
            print(f"{module_id}: missing from device")
        elif missing or needs_install:
            action = "reflash" if needs_reflash(current) and current_digest == digest else "install"
            print(f"{module_id}: {action} pinned archive ({'enabled' if enabled else 'disabled'})")
        elif needs_toggle:
            print(f"{module_id}: {'enable' if enabled else 'disable'}")
        elif flag(current.get("update")):
            print(f"{module_id}: staged, reboot required")
        else:
            print(f"{module_id}: matches")
        pending |= (missing and archive is not None) or needs_install or needs_toggle
        if not apply or not ((missing and archive is not None) or needs_install or needs_toggle):
            continue
        if needs_install or (missing and archive is not None):
            install(device, module_id, archive, digest)
        if enabled:
            ksu(device, "module", "enable", module_id)
        else:
            ksu(device, "module", "disable", module_id)
        updated = modules(device).get(module_id, {})
        updated_enabled = flag(updated.get("enabled"), not flag(updated.get("disable")))
        if archive is not None and (receipt(device, module_id) != digest or updated_enabled != enabled):
            raise RuntimeError(f"{module_id}: post-apply state does not match the declaration")
        print(f"{module_id}: verified, reboot if KernelSU staged the module")
    return 3 if pending and not apply else 0


# Never revoke these: the deploy tooling itself runs through `adb shell su`.
PROTECTED = {"com.android.shell"}
PACKAGE = re.compile(r"[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+")


def profile(device, package):
    raw = ksu(device, "profile", "get", package)
    data = json.loads(raw)
    if data.get("key") != package:
        raise RuntimeError(f"{package}: ksud returned a profile for {data.get('key')!r}")
    return data


def profiles(device):
    # One root shell for every package; each `ksud profile get` prints pretty JSON.
    script = 'for p in $(pm list packages | cut -d: -f2); do ksud profile get "$p" | tr -d "\\n"; echo; done'
    result = {}
    for line in deploy.root_shell(device, "sh", "-c", script).splitlines():
        if line.strip():
            data = json.loads(line)
            result[data["key"]] = data
    return result


def set_profile(device, data):
    remote = f"/data/local/tmp/ksu-profile-{data['key']}.json"
    with tempfile.TemporaryDirectory(prefix="ksu-") as directory:
        local = Path(directory) / "profile.json"
        local.write_text(json.dumps(data), encoding="utf-8")
        device.adb("push", str(local), remote)
    try:
        ksu(device, "profile", "set", remote)
    finally:
        deploy.root_shell(device, "rm", "-f", remote)


def reconcile_root(device, allowed, apply):
    current_profiles = profiles(device)
    installed = set(current_profiles)
    pending = False
    for package in sorted(installed - PROTECTED):
        if not PACKAGE.fullmatch(package):
            continue
        current = current_profiles[package]
        want = package in allowed
        if bool(current.get("allow_su")) == want:
            continue
        pending = True
        print(f"{package}: {'grant' if want else 'revoke'} root")
        if not apply:
            continue
        updated = dict(current, stored=True, allow_su=want)
        # ksud ignores the new mode if the opposite mode's block is still present.
        updated.pop("non_root" if want else "root", None)
        if want:
            updated.setdefault("root", {
                "use_default": True, "uid": 0, "gid": 0, "groups": [], "capabilities": [],
                "selinux_domain": "u:r:ksu:s0", "namespace": "inherited", "flags": ["NO_NEW_PRIVS"],
            })
        else:
            updated.setdefault("non_root", {"use_default": True, "umount_modules": True})
        set_profile(device, updated)
        if bool(profile(device, package).get("allow_su")) != want:
            raise RuntimeError(f"{package}: root grant did not take effect")
    for package in sorted(allowed - installed):
        print(f"{package}: root declared but app not installed")
    if not pending:
        print("root grants: match")
    return 3 if pending and not apply else 0


def read_root(path):
    allowed = set(json.loads(path.read_text(encoding="utf-8")))
    bad = [p for p in allowed if not PACKAGE.fullmatch(p) or p in PROTECTED]
    if bad:
        raise ValueError(f"Invalid root declaration: {sorted(bad)}")
    return allowed


DETACH_BIN = "/data/adb/modules/zygisk-detach/detach"
DETACH_STATE = "/data/adb/zygisk-detach/detach.bin"


def reconcile_detach(device, packages, apply):
    # Serialize with the module's own binary so the format tracks its version.
    work = "/data/local/tmp/ksu-detach"
    text = "\\n".join(sorted(packages))
    script = (
        f'set -e; rm -rf {work}; mkdir -p {work}; printf "{text}\\n" > {work}/detach.txt; '
        f'{DETACH_BIN} serialize {work}/detach.txt {work}/detach.bin >/dev/null; '
        f'if cmp -s {work}/detach.bin {DETACH_STATE}; then echo match; else echo drift; fi'
    )
    if not packages:
        script = f'if [ -s {DETACH_STATE} ]; then echo drift; else echo match; fi'
    state = deploy.root_shell(device, "sh", "-c", script).splitlines()[-1]
    if state == "match":
        print("zygisk-detach list: match")
        return 0
    print(f"zygisk-detach list: set to {sorted(packages) or 'nothing'}")
    if not apply:
        return 3
    if packages:
        deploy.root_shell(device, "sh", "-c", f"mkdir -p {DETACH_STATE.rsplit('/', 1)[0]} && cp {work}/detach.bin {DETACH_STATE} && chmod 644 {DETACH_STATE}")
    else:
        deploy.root_shell(device, "rm", "-f", DETACH_STATE)
    deploy.root_shell(device, "rm", "-rf", work)
    # The hook reads the list when Play Store starts.
    device.shell("am", "force-stop", "com.android.vending")
    print("zygisk-detach list: written, Play Store restarted")
    return 0


AURORA = "com.aurora.store"
AURORA_PREFS = f"/data/data/{AURORA}/shared_prefs/{AURORA}_preferences.xml"
AURORA_BLACKLIST = re.compile(r'\s*<string name="PREFERENCE_BLACKLIST">(.*?)</string>|\s*<string name="PREFERENCE_BLACKLIST" */>', re.S)


def aurora_blacklist(xml):
    match = AURORA_BLACKLIST.search(xml)
    if not match or not match.group(1):
        return set()
    return set(json.loads(html.unescape(match.group(1))))


def set_aurora_blacklist(xml, packages):
    value = escape(json.dumps(sorted(packages), indent=4), {'"': "&quot;", "\n": "&#10;"})
    entry = f'\n    <string name="PREFERENCE_BLACKLIST">{value}</string>'
    if AURORA_BLACKLIST.search(xml):
        return AURORA_BLACKLIST.sub(lambda _: entry, xml, count=1)
    return xml.replace("\n</map>", f"{entry}\n</map>", 1)


def reconcile_aurora(device, packages, apply):
    # Aurora's update blacklist mirrors zygisk-detach: the same patched apps must not update from either store.
    if not device.shell("pm", "path", AURORA).strip():
        print("aurora blacklist: Aurora Store not installed, skipped")
        return 0
    xml = deploy.root_shell(device, "sh", "-c", f"cat {AURORA_PREFS} 2>/dev/null || true")
    if not xml.strip():
        print("aurora blacklist: no preferences yet (open Aurora once), skipped")
        return 0
    current = aurora_blacklist(xml)
    if current == packages:
        print("aurora blacklist: match")
        return 0
    print(f"aurora blacklist: set to {sorted(packages) or 'nothing'} (was {sorted(current) or 'nothing'})")
    if not apply:
        return 3
    # Stop first: a running Aurora rewrites its prefs from memory on exit.
    device.shell("am", "force-stop", AURORA)
    remote = "/data/local/tmp/ksu-aurora-prefs.xml"
    with tempfile.TemporaryDirectory(prefix="ksu-") as directory:
        local = Path(directory) / "prefs.xml"
        local.write_text(set_aurora_blacklist(xml, packages), encoding="utf-8")
        device.adb("push", str(local), remote)
    # In-place write keeps the app's owner and SELinux label.
    deploy.root_shell(device, "sh", "-c", f"cat {remote} > {AURORA_PREFS} && rm -f {remote}")
    print("aurora blacklist: written")
    return 0


def read_detach(path):
    packages = set(json.loads(path.read_text(encoding="utf-8")))
    bad = sorted(p for p in packages if not PACKAGE.fullmatch(p))
    if bad:
        raise ValueError(f"Invalid zygisk-detach declaration: {bad}")
    return packages


def same(have, want):
    # Declared lists are sets on the device (order is not meaningful).
    if isinstance(want, list) and isinstance(have, list):
        return sorted(map(json.dumps, have)) == sorted(map(json.dumps, want))
    return have == want


def merge_config(current, declared, exact_maps=()):
    """Overlay declared keys on current; maps in exact_maps keep only declared entries,
    each merged onto its on-device entry so unset fields keep their values."""
    merged = dict(current)
    drift = []
    for key, want in declared.items():
        have = current.get(key)
        if key in exact_maps:
            have = have or {}
            entries = {}
            for name in sorted(set(have) | set(want)):
                if name not in want:
                    drift.append(f"{key}.{name}: remove")
                    continue
                old = have.get(name) or {}
                entries[name] = dict(old, **want[name])
                changed = [f for f, v in want[name].items() if not same(old.get(f), v)]
                if name not in have:
                    drift.append(f"{key}.{name}: add")
                elif changed:
                    drift.append(f"{key}.{name}: {', '.join(changed)}")
            merged[key] = entries
        elif not same(have, want):
            drift.append(f"{key}: {json.dumps(have)} -> {json.dumps(want)}")
            merged[key] = want
    return merged, drift


def reconcile_json(device, label, path, declared, apply, exact_maps=(), restart=()):
    raw = deploy.root_shell(device, "sh", "-c", f"cat {path} 2>/dev/null || true")
    current = json.loads(raw) if raw.strip() else {}
    merged, drift = merge_config(current, declared, exact_maps)
    if not drift:
        print(f"{label}: match")
        return 0
    for line in drift:
        print(f"{label}: {line}")
    if not apply:
        return 3
    remote = f"/data/local/tmp/ksu-{label}.json"
    with tempfile.TemporaryDirectory(prefix="ksu-") as directory:
        local = Path(directory) / "config.json"
        local.write_text(json.dumps(merged, indent=2), encoding="utf-8")
        device.adb("push", str(local), remote)
    # Write in place so owner/SELinux label stay; the close also wakes file watchers.
    deploy.root_shell(device, "sh", "-c", f"cat {remote} > {path} && rm -f {remote}")
    for package in sorted(restart):
        device.shell("am", "force-stop", package)
    print(f"{label}: written")
    return 0


VECTOR_CLI = "/data/adb/lspd/cli"


def vector(device, *args):
    out = deploy.root_shell(device, VECTOR_CLI, "--json", *args)
    data = json.loads(out[out.index("{"):])
    if not data.get("success"):
        raise RuntimeError(f"vector-cli {' '.join(args)}: {data}")
    return data.get("data")


def reconcile_vector(device, scopes, apply):
    installed = {m["PACKAGE"]: m["STATUS"] == "enabled" for m in vector(device, "modules", "ls")}
    pending = False
    for module in sorted(set(installed) | set(scopes)):
        if module not in installed:
            print(f"vector {module}: not installed (install the APK first)")
            pending = True
            continue
        want = {f"{p}/0" for p in scopes.get(module, [])}
        have = {f"{s['APP_PACKAGE']}/{s['USER_ID']}" for s in vector(device, "scope", "ls", module)}
        enable = bool(want)
        if module in scopes and have != want:
            pending = True
            print(f"vector {module}: scope {sorted(have)} -> {sorted(want)}")
            if apply:
                if want:
                    vector(device, "scope", "set", module, *sorted(want))
                else:
                    vector(device, "scope", "rm", module, *sorted(have))
        if installed[module] != enable:
            pending = True
            print(f"vector {module}: {'enable' if enable else 'disable'}")
            if apply:
                vector(device, "modules", "enable" if enable else "disable", module)
    if not pending:
        print("vector: match")
    elif apply:
        print("vector: applied, force-stop or reboot the scoped apps to load changes")
    return 3 if pending and not apply else 0


def read_vector(path):
    scopes = json.loads(path.read_text(encoding="utf-8"))
    bad = [m for m, targets in scopes.items() if not PACKAGE.fullmatch(m) or not all(t == "android" or PACKAGE.fullmatch(t) for t in targets)]
    if bad:
        raise ValueError(f"Invalid Vector declaration: {sorted(bad)}")
    return scopes


def reconcile_uninstall(device, packages, apply):
    # `pm list packages --user 0` lists only apps installed for the owner.
    present = {line.removeprefix("package:") for line in device.shell("pm", "list", "packages", "--user", "0").splitlines()}
    pending = sorted(packages & present)
    if not pending:
        print("uninstall list: match")
        return 0
    for package in pending:
        print(f"uninstall {package}")
        if apply:
            device.shell("pm", "uninstall", "--user", "0", package)
    return 0 if apply else 3


def read_uninstall(path):
    packages = set(json.loads(path.read_text(encoding="utf-8")))
    bad = sorted(p for p in packages if not PACKAGE.fullmatch(p) or p in PROTECTED)
    if bad:
        raise ValueError(f"Invalid uninstall declaration: {bad}")
    return packages


NUKER_DIR = "/data/adb/system_app_nuker"
NUKER_LIST = f"{NUKER_DIR}/nuke_list.txt"
NUKER_SCRIPT = "/data/adb/modules/system_app_nuker/nuke.sh"


def reconcile_nuke(device, packages, apply):
    # nuke_list.txt lines are "<pkg> <apk path> <label>"; only the package column is declared,
    # nuke.sh fills in paths itself (it can't see already-nuked apps through pm).
    raw = deploy.root_shell(device, "sh", "-c", f"cat {NUKER_LIST} 2>/dev/null || true")
    current = {line.split()[0] for line in raw.splitlines() if line.strip() and not line.startswith("#")}
    if current == packages:
        print("app nuker list: match")
        return 0
    for package in sorted(packages - current):
        print(f"app nuker: remove {package}")
    for package in sorted(current - packages):
        print(f"app nuker: restore {package}")
    if not apply:
        return 3
    # Keep saved paths for packages already listed; nuke.sh needs them once the app is hidden.
    keep = [line for line in raw.splitlines() if line.strip() and line.split()[0] in packages]
    lines = keep + [f"{p}  {p}" for p in sorted(packages - current)]
    text = "".join(f"{line}\n" for line in lines)
    remote = "/data/local/tmp/ksu-nuke_list.txt"
    with tempfile.TemporaryDirectory(prefix="ksu-") as directory:
        local = Path(directory) / "nuke_list.txt"
        local.write_text(text, encoding="utf-8")
        device.adb("push", str(local), remote)
    # Same handoff as the WebUI: back up the old list, write the new one, run nuke.sh.
    deploy.root_shell(device, "sh", "-c", (
        f"set -e; cp -f {NUKER_LIST} {NUKER_LIST}.old 2>/dev/null || true; "
        f"cp -f {NUKER_DIR}/raw_whiteouts.txt {NUKER_DIR}/raw_whiteouts.txt.old 2>/dev/null || true; "
        f"cat {remote} > {NUKER_LIST}; rm -f {remote}; sh {NUKER_SCRIPT}"
    ))
    print("app nuker: list written, reboot to apply")
    return 0


def read_nuke(path):
    packages = set(json.loads(path.read_text(encoding="utf-8")))
    bad = sorted(p for p in packages if not PACKAGE.fullmatch(p) or p in PROTECTED)
    if bad:
        raise ValueError(f"Invalid app nuker declaration: {bad}")
    return packages


DUCK_CONFIG = "/data/adb/modules/duckusb_zygisk/config.json"


def reconcile_duck(device, config, apply):
    if deploy.root_shell(device, "sh", "-c", f"[ -f {DUCK_CONFIG} ] && echo yes || echo no") != "yes":
        print("duckusb: module config missing (install duckusb_zygisk first)")
        return 3
    return reconcile_json(device, "duckusb", DUCK_CONFIG, config, apply, restart=config.get("targets", []))


def read_duck(path):
    config = json.loads(path.read_text(encoding="utf-8"))
    bad = [k for k, v in config.items() if k != "targets" and not isinstance(v, bool)]
    bad += [p for p in config.get("targets", []) if not PACKAGE.fullmatch(p)]
    if bad:
        raise ValueError(f"Invalid DuckUSB declaration: {sorted(bad)}")
    return config


OMK_DIR = "/data/misc/keystore/omk"
OMK_SEEDS = ("kak_seed", "root_kek_seed", "shared_secret_nonce", "shared_secret_seed")
HEX32 = re.compile(r"[0-9a-fA-F]{64}")


def check_omk(device):
    """Report OhMyKeymint health. Read-only: reseeding orphans data/keymaster.db, so it stays manual."""
    script = (
        f"[ -d /data/adb/modules/oh_my_keymint ] || {{ echo absent; exit 0; }}; "
        f"cat {OMK_DIR}/config.toml 2>/dev/null; echo @@; "
        "pidof keymint >/dev/null && echo running || echo stopped; echo @@; "
        f"grep -F 'fatal startup error' {OMK_DIR}/logs/keymint.log 2>/dev/null | tail -1"
    )
    output = deploy.root_shell(device, "sh", "-c", script)
    if output.strip() == "absent":
        return 0
    config, state, fatal = (output.split("@@") + ["", ""])[:3]
    problems = []
    for seed in OMK_SEEDS:
        match = re.search(rf'^{seed}\s*=\s*"([^"]*)"', config, re.M)
        if not match or not HEX32.fullmatch(match.group(1)):
            problems.append(f"{seed} is not 32-byte hex")
    if state.strip() != "running":
        problems.append("keymint daemon not running" + (f" ({fatal.strip()[:160]})" if fatal.strip() else ""))
    for problem in problems:
        print(f"oh_my_keymint: {problem}")
    if problems:
        print(f"oh_my_keymint: fix {OMK_DIR}/config.toml by hand (seeds must be 32-byte hex)")
        return 3
    print("oh_my_keymint: healthy")
    return 0


def reconcile_hma(device, config, apply):
    found = deploy.root_shell(device, "sh", "-c", "ls -d /data/misc/hide_my_applist_*/config.json 2>/dev/null || true").split()
    if len(found) != 1:
        print(f"hma-oss: expected one config.json, found {len(found) or 'none'} (open HMA-OSS once after install)")
        return 3
    return reconcile_json(device, "hma-oss", found[0], config, apply, exact_maps=("scope",), restart=config.get("scope", {}))


def read_hma(path):
    config = json.loads(path.read_text(encoding="utf-8"))
    bad = [k for k in config if not re.fullmatch(r"[A-Za-z]+", k) or k == "configVersion"]
    bad += [p for p in config.get("scope", {}) if not PACKAGE.fullmatch(p)]
    if bad:
        raise ValueError(f"Invalid HMA-OSS declaration: {sorted(bad)}")
    return config


SUSFS_CONFIG = "/data/adb/susfs4ksu/config.sh"
FEATURE = re.compile(r"[a-z_]+")
SUSFS_KEY = re.compile(r"[a-z_]+")
SUSFS_VALUE = re.compile(r"[0-9]+|'[A-Za-z0-9 #:._-]*'")
ABSENT_PATH = re.compile(r"/data/adb/[A-Za-z0-9._/-]+")


def feature_value(device, name):
    for line in ksu(device, "feature", "get", name).splitlines():
        if line.startswith("Value:"):
            return int(line.split(":", 1)[1])
    raise RuntimeError(f"ksud feature get {name}: no value reported")


def read_susfs(device):
    config = {}
    for line in deploy.root_shell(device, "cat", SUSFS_CONFIG).splitlines():
        key, sep, value = line.partition("=")
        if sep and SUSFS_KEY.fullmatch(key):
            config[key] = value
    return config


def ensure_shell_grant(device, apply):
    # With adb_root off, `adb shell su` only works through a stored Shell grant.
    current = profile(device, "com.android.shell")
    if current.get("allow_su") and current.get("stored"):
        return False
    print("com.android.shell: store root grant (needed once adb_root is off)")
    if apply:
        updated = dict(current, stored=True, allow_su=True)
        updated.pop("non_root", None)
        updated.setdefault("root", {
            "use_default": True, "uid": 0, "gid": 0, "groups": [], "capabilities": [],
            "selinux_domain": "u:r:ksu:s0", "namespace": "inherited", "flags": ["NO_NEW_PRIVS"],
        })
        set_profile(device, updated)
        after = profile(device, "com.android.shell")
        if not (after.get("allow_su") and after.get("stored")):
            raise RuntimeError("com.android.shell: root grant did not take effect")
    return True


def reconcile_hiding(device, hiding, apply):
    pending = False
    if hiding.get("features", {}).get("adb_root") == 0:
        pending = ensure_shell_grant(device, apply)
    changed_features = False
    for name, want in sorted(hiding.get("features", {}).items()):
        have = feature_value(device, name)
        if have == want:
            continue
        pending = True
        print(f"feature {name}: {have} -> {want}")
        if apply:
            try:
                ksu(device, "feature", "set", name, str(want))
            except subprocess.CalledProcessError:
                # selinux_hide reports EAGAIN while its hook initializes but still takes the value.
                if feature_value(device, name) != want:
                    raise
            changed_features = True
    if changed_features:
        ksu(device, "feature", "save")

    susfs = hiding.get("susfs", {})
    if susfs:
        current = read_susfs(device)
        drift = {k: v for k, v in sorted(susfs.items()) if current.get(k) != v}
        for key, value in drift.items():
            pending = True
            print(f"susfs {key}: {current.get(key, '<unset>')} -> {value}")
        if apply and drift:
            # Replace existing keys in place, append missing ones.
            script = "set -e; " + "; ".join(
                f"if grep -q '^{k}=' {SUSFS_CONFIG}; then sed -i \"s|^{k}=.*|{k}={v}|\" {SUSFS_CONFIG}; "
                f"else echo \"{k}={v}\" >> {SUSFS_CONFIG}; fi"
                for k, v in drift.items()
            )
            deploy.root_shell(device, "sh", "-c", script)
            after = read_susfs(device)
            if any(after.get(k) != v for k, v in drift.items()):
                raise RuntimeError("susfs config did not take the declared values")

    for path in hiding.get("absentPaths", []):
        present = deploy.root_shell(device, "sh", "-c", f"[ -e {path} ] && echo yes || echo no")
        if present != "yes":
            continue
        pending = True
        print(f"remove {path}")
        if apply:
            deploy.root_shell(device, "rm", "-f", path)

    if not pending:
        print("hiding: match")
    elif apply:
        print("hiding: applied, reboot to activate")
    return 3 if pending and not apply else 0


def read_hiding(path):
    hiding = json.loads(path.read_text(encoding="utf-8"))
    bad = [k for k, v in hiding.get("features", {}).items() if not FEATURE.fullmatch(k) or v not in (0, 1)]
    bad += [k for k, v in hiding.get("susfs", {}).items() if not SUSFS_KEY.fullmatch(k) or not SUSFS_VALUE.fullmatch(v)]
    bad += [p for p in hiding.get("absentPaths", []) if not ABSENT_PATH.fullmatch(p) or ".." in p]
    if bad:
        raise ValueError(f"Invalid hiding declaration: {sorted(bad)}")
    return hiding


def read_manifest(path):
    declared = []
    entries = json.loads(path.read_text(encoding="utf-8")).items()
    # Lower `order` installs first (e.g. Zygisk Next before modules whose installer
    # checks for it); ties keep name order.
    for module_id, entry in sorted(entries, key=lambda item: (item[1].get("order", 100), item[0])):
        if not MODULE_ID.fullmatch(module_id):
            raise ValueError(f"Invalid KernelSU declaration: {module_id}")
        if entry.get("absent") is True:
            declared.append((module_id, None, None, None))
            continue
        if not isinstance(entry.get("enable"), bool):
            raise ValueError(f"Invalid KernelSU declaration: {module_id}")
        archive = entry.get("archive")
        if archive is None:
            declared.append((module_id, None, None, entry["enable"]))
            continue
        archive = Path(archive)
        with ZipFile(archive) as zipped:
            ids = [line.removeprefix("id=") for line in zipped.read("module.prop").decode().splitlines() if line.startswith("id=")]
        if ids != [module_id]:
            raise ValueError(f"{archive}: module.prop ID does not match {module_id}")
        declared.append((module_id, archive, hashlib.sha256(archive.read_bytes()).hexdigest(), entry["enable"]))
    return declared


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--tailscale", type=Path, help="JSON of Shellscaled client preferences")
    parser.add_argument("--tailscale-only", action="store_true", help="reconcile only Shellscaled and its preferences")
    parser.add_argument("--only", metavar="MODULE_ID", help="reconcile only this declared module")
    parser.add_argument("--identity", action="append", default=[], metavar="PROP=VALUE", help="getprop value the device must report (repeatable, at least one)")
    parser.add_argument("--root", type=Path, help="JSON list of packages allowed root; all others are revoked")
    parser.add_argument("--detach", type=Path, help="JSON list of packages zygisk-detach hides from Play Store (also Aurora's blacklist)")
    parser.add_argument("--hiding", type=Path, help="JSON of ksud features, susfs4ksu config keys and paths that must be absent")
    parser.add_argument("--duck", type=Path, help="JSON of DuckUSB config keys and targets")
    parser.add_argument("--hma", type=Path, help="JSON of HMA-OSS config keys and per-app scope")
    parser.add_argument("--nuke", type=Path, help="JSON list of system packages System App Nuker removes")
    parser.add_argument("--vector", type=Path, help="JSON of Vector module -> app scope list")
    parser.add_argument("--uninstall", type=Path, help="JSON list of preinstalled user apps to pm uninstall")
    parser.add_argument("command", choices=("plan", "apply"), nargs="?", default="plan")
    args = parser.parse_args()
    if args.only and args.tailscale_only:
        parser.error("choose only one module filter")
    if not args.identity or any("=" not in item for item in args.identity):
        parser.error("pass the device identity as --identity PROP=VALUE")
    identity = dict(item.split("=", 1) for item in args.identity)
    declared = read_manifest(args.manifest)
    tailscale = read_tailscale(args.tailscale) if args.tailscale else None
    if args.tailscale_only:
        declared = [entry for entry in declared if entry[0] == "shellscaled"]
        if len(declared) != 1 or tailscale is None:
            parser.error("--tailscale-only needs the Shellscaled module and its preferences")
    if args.only:
        declared = [entry for entry in declared if entry[0] == args.only]
        if len(declared) != 1:
            parser.error(f"--only {args.only}: no such declared module")
    manage_tailscale = tailscale is not None and any(entry[0] == "shellscaled" and entry[3] for entry in declared)
    device = deploy.AdbDevice(args.serial)
    device.adb_path = args.adb
    if device.adb("get-state") != "device":
        raise RuntimeError("Unlock the device and authorize USB debugging")
    for key, expected in identity.items():
        actual = device.shell("getprop", key)
        if actual != expected:
            raise RuntimeError(f"identity mismatch for {key}: expected {expected!r}, got {actual!r}")
    deploy.require_root(device)
    try:
        ksu(device, "debug", "version")
    except subprocess.CalledProcessError as error:
        raise RuntimeError("KernelSU/ReSukiSU ksud is not available to this rooted shell") from error
    status = reconcile(device, declared, args.command == "apply")
    if manage_tailscale:
        status = max(status, reconcile_tailscale(device, tailscale, args.command == "apply"))
    if args.tailscale_only or args.only:
        return status
    status = max(status, check_omk(device))
    if args.root is not None:
        status = max(status, reconcile_root(device, read_root(args.root), args.command == "apply"))
    if args.detach is not None:
        detach = read_detach(args.detach)
        status = max(status, reconcile_detach(device, detach, args.command == "apply"))
        status = max(status, reconcile_aurora(device, detach, args.command == "apply"))
    if args.hiding is not None:
        status = max(status, reconcile_hiding(device, read_hiding(args.hiding), args.command == "apply"))
    if args.duck is not None:
        status = max(status, reconcile_duck(device, read_duck(args.duck), args.command == "apply"))
    if args.hma is not None:
        status = max(status, reconcile_hma(device, read_hma(args.hma), args.command == "apply"))
    if args.nuke is not None:
        status = max(status, reconcile_nuke(device, read_nuke(args.nuke), args.command == "apply"))
    if args.vector is not None:
        status = max(status, reconcile_vector(device, read_vector(args.vector), args.command == "apply"))
    if args.uninstall is not None:
        status = max(status, reconcile_uninstall(device, read_uninstall(args.uninstall), args.command == "apply"))
    return status


if __name__ == "__main__":
    try:
        sys.exit(main())
    except subprocess.CalledProcessError as error:
        print(f"KSU: {(error.stderr or '').strip() or error}", file=sys.stderr)
        sys.exit(1)
    except (BadZipFile, OSError, ValueError, RuntimeError, KeyError, json.JSONDecodeError) as error:
        print(f"KSU: {error}", file=sys.stderr)
        sys.exit(1)
