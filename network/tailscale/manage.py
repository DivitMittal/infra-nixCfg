"""Operate the personal tailnet from a private, tailnet-specific state directory."""

import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request


sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "_common"))
import tofu_runner  # noqa: E402


APP_NAME = "tailscale-personal"
ALLOWED_MODES = {
    "snapshot",
    "init",
    "validate",
    "plan",
    "rotate-t1",
    "import-lan-dns",
    "apply",
    "show",
    "export-secrets",
    "export-t1",
    "export-operator",
}


def request(url, headers, data=None):
    req = urllib.request.Request(url, headers=headers, data=data)
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        raise RuntimeError(f"Tailscale API returned HTTP {error.code}; response withheld") from None


def api_headers():
    key = tofu_runner.resolve_secret(("TAILSCALE_API_KEY",))
    if not key:
        client = tofu_runner.resolve_secret(("TAILSCALE_OAUTH_CLIENT_ID",))
        secret = tofu_runner.resolve_secret(("TAILSCALE_OAUTH_CLIENT_SECRET",))
        if not client or not secret:
            raise RuntimeError("Supply a policy-reading Tailscale API key or OAuth credentials")
        payload = urllib.parse.urlencode({
            "grant_type": "client_credentials",
            "client_id": client,
            "client_secret": secret,
        }).encode()
        key = request(
            "https://api.tailscale.com/api/v2/oauth/token",
            {"Content-Type": "application/x-www-form-urlencoded"},
            payload,
        )["access_token"]
    return {"Authorization": "Bearer " + key, "Accept": "application/json"}


def snapshot(directory, tailnet):
    target = directory / "policy-baseline.json"
    if target.exists():
        raise RuntimeError("Policy baseline exists; review it instead of overwriting it")
    policy = request(
        "https://api.tailscale.com/api/v2/tailnet/" + urllib.parse.quote(tailnet, safe="") + "/acl",
        api_headers(),
    )
    if not isinstance(policy, dict):
        raise RuntimeError("API did not return a JSON policy object")
    with target.open("x") as out:
        json.dump(policy, out, indent=2)
        out.write("\n")
    print(f"Saved existing policy to {target}. Review before planning.")


def export_secrets(directory, router_only=False, operator=False):
    recipient = os.environ.get("TAILSCALE_AGE_RECIPIENT", "")
    destination = os.environ.get("TAILSCALE_SECRETS_DIR", "")
    if not recipient or not destination:
        raise RuntimeError(
            "Set TAILSCALE_AGE_RECIPIENT and TAILSCALE_SECRETS_DIR (the private repo's secrets directory)"
        )
    result = subprocess.run(["tofu", "output", "-json"], cwd=directory, capture_output=True, check=False)
    if result.returncode:
        raise RuntimeError("Cannot read encrypted state outputs; command output withheld")
    outputs = json.loads(result.stdout)
    if operator:
        files = {
            "operator_client_id": "network/tailscale/operator-client-id.age",
            "operator_client_secret": "network/tailscale/operator-client-secret.age",
        }
    elif router_only:
        files = {"t1_auth_key": Path("homelab") / "T1-tailscale.age"}
    else:
        files = {
            "ci_client_id": "ci/infra-nixCfg/ts_oauth_client_id.age",
            "ci_client_secret": "ci/infra-nixCfg/ts_oauth_secret.age",
        }
    # Check every destination first; exporting must never replace existing keys.
    for name, relative in files.items():
        if (Path(destination) / relative).exists():
            raise RuntimeError(f"Encrypted destination already exists: {relative}")
        if not outputs.get(name, {}).get("value"):
            raise RuntimeError(f"Missing output {name}; import cannot recover generated secrets")
    for name, relative in files.items():
        target = Path(destination) / relative
        target.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        # age, not rage: the repo recipient is a post-quantum age1pq1 key.
        encrypted = subprocess.run(
            ["age", "--encrypt", "--recipient", recipient],
            input=outputs[name]["value"].encode(),
            capture_output=True,
            check=False,
        )
        if encrypted.returncode:
            raise RuntimeError("Encryption failed; command output withheld")
        fd = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "wb") as out:
            out.write(encrypted.stdout)
        print(f"Wrote encrypted {target}")


def main():
    os.umask(0o077)
    mode = sys.argv[1] if len(sys.argv) > 1 else "plan"
    if mode not in ALLOWED_MODES or len(sys.argv) > 2:
        raise RuntimeError(
            "Usage: tailscale-personal [snapshot|init|validate|plan|rotate-t1|import-lan-dns|apply|show|export-secrets|export-t1|export-operator]"
        )
    tailnet = os.environ.get("TAILSCALE_TAILNET", "").strip()
    if not tailnet:
        raise RuntimeError("Set TAILSCALE_TAILNET explicitly to the personal tailnet ID")
    # A different account must never reuse this tailnet's state or policy baseline.
    account = hashlib.sha256(tailnet.encode()).hexdigest()[:20]
    directory = tofu_runner.ensure_state_dir(tofu_runner.state_directory("tailscale", account))
    if mode == "snapshot":
        snapshot(directory, tailnet)
        return

    tofu_runner.require_state_passphrase()
    tofu_runner.stage_config(directory, mode, require_lock=True)
    if mode in {"init", "validate"}:
        subprocess.run(["tofu", mode], cwd=directory, check=True)
        return

    baseline = directory / "policy-baseline.json"
    if not baseline.is_file():
        raise RuntimeError("Run snapshot, then review policy-baseline.json before planning")
    env = dict(os.environ)
    env["TF_VAR_base_policy"] = baseline.read_text()

    if mode in {"export-secrets", "export-t1", "export-operator"}:
        export_secrets(directory, router_only=mode == "export-t1", operator=mode == "export-operator")
        return
    if mode == "import-lan-dns":
        if env.get("TF_VAR_enable_lan_dns") != "true":
            raise RuntimeError("Set TF_VAR_enable_lan_dns=true before importing the existing .lan resolver")
        subprocess.run(
            ["tofu", "import", "tailscale_dns_split_nameservers.lan[0]", "lan"],
            cwd=directory,
            env=env,
            check=True,
        )
        return
    if mode == "rotate-t1":
        if env.get("TF_VAR_enable_t1_enrollment") != "true":
            raise RuntimeError("Set TF_VAR_enable_t1_enrollment=true before planning T1 enrollment")
        tofu_runner.run_tofu_lifecycle(
            APP_NAME,
            directory,
            "plan",
            ["-replace=tailscale_tailnet_key.t1[0]"],
            env,
        )
        return
    tofu_runner.run_tofu_lifecycle(APP_NAME, directory, mode, [], env)


if __name__ == "__main__":
    # API errors and credential-export subprocess failures never include bodies.
    tofu_runner.run_cli(main, APP_NAME, caught_errors=(urllib.error.URLError,))
