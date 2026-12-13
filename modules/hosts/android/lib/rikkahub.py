"""Reconcile one RikkaHub OpenAI provider, preserving other DataStore entries."""

import argparse
import base64
import json
import re
import sys
import tempfile
import uuid

import deploy
import prefs

PACKAGE = "me.rerere.rikkahub"
STORE = f"/data/data/{PACKAGE}/files/datastore/settings.preferences_pb"
PROVIDER_ID = str(uuid.uuid5(uuid.NAMESPACE_URL, "infra-nixCfg/rikkahub/T3/CLIProxyAPI"))


def varint(n):
    result = bytearray()
    while n >= 128:
        result.append((n & 127) | 128)
        n >>= 7
    result.append(n)
    return bytes(result)


def read_varint(data, pos):
    value = 0
    for shift in range(0, 70, 7):
        byte = data[pos]
        pos += 1
        value |= (byte & 127) << shift
        if byte < 128:
            return value, pos
    raise ValueError("invalid protobuf varint")


def fields(data):
    """Read wire fields, retaining exact bytes for anything not reconciled."""
    pos = 0
    while pos < len(data):
        start = pos
        tag, pos = read_varint(data, pos)
        wire = tag & 7
        value = None
        if wire == 2:
            size, pos = read_varint(data, pos)
            value = data[pos:pos + size]
            pos += size
        elif wire == 0:
            _, pos = read_varint(data, pos)
        elif wire in (1, 5):
            pos += 8 if wire == 1 else 4
        else:
            raise ValueError("unsupported protobuf wire type")
        if pos > len(data) or tag < 8:
            raise ValueError("invalid protobuf field")
        yield tag >> 3, value, data[start:pos]


def message(field, value):
    return varint((field << 3) | 2) + varint(len(value)) + value


def update(data, url, key, models=()):
    result = []
    found = False
    for field, value, raw in fields(data):
        entry = list(fields(value)) if field == 1 and value is not None else []
        if not any(n == 1 and v == b"providers" for n, v, _ in entry):
            result.append(raw)
            continue
        if found:
            raise ValueError("duplicate providers entry")
        found = True
        stored = [v for n, v, _ in entry if n == 2]
        if len(stored) != 1 or stored[0] is None:
            raise ValueError("unrecognized providers entry")
        values = list(fields(stored[0]))
        if len(values) != 1 or values[0][0] != 5 or values[0][1] is None:
            raise ValueError("expected DataStore string for providers")
        providers = json.loads(values[0][1])
        if not isinstance(providers, list) or not all(isinstance(p, dict) for p in providers):
            raise ValueError("expected RikkaHub provider list")
        matches = [p for p in providers if p.get("id") == PROVIDER_ID or p.get("name") == "CLIProxyAPI (T3)"]
        if len(matches) > 1 or any(p.get("type") != "openai" for p in matches):
            raise ValueError("conflicting CLIProxyAPI providers")
        provider = matches[0] if matches else {"id": PROVIDER_ID}
        wanted = {"type": "openai", "name": "CLIProxyAPI (T3)", "enabled": True, "baseUrl": url, "apiKey": key}
        if not provider.get("models") and models:
            wanted["models"] = [{"modelId": model, "displayName": model,
                                 "id": str(uuid.uuid5(uuid.UUID(PROVIDER_ID), model))} for model in models]
        if matches and all(provider.get(k) == v for k, v in wanted.items()):
            result.append(raw)
            continue
        provider.update(wanted)
        if not matches:
            providers.append(provider)
        encoded = json.dumps(providers, ensure_ascii=False, separators=(",", ":")).encode()
        result.append(message(1, b"".join(message(2, message(5, encoded)) if n == 2 else r for n, _, r in entry)))
    if not found:
        raise ValueError("providers entry missing, start RikkaHub once before applying")
    return b"".join(result)


def read(device):
    return base64.b64decode(deploy.root_shell(device, "base64", STORE))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--base-url", required=True)
    parser.add_argument("--model", action="append", default=[])
    parser.add_argument("--identity", action="append", required=True, metavar="PROP=VALUE")
    parser.add_argument("command", choices=("plan", "apply"))
    args = parser.parse_args()
    key = sys.stdin.readline().rstrip("\r\n")
    if not key:
        parser.error("pass the API key on stdin")
    device = deploy.AdbDevice(args.serial)
    prefs.verify_identity(device, dict(item.split("=", 1) for item in args.identity))
    deploy.require_root(device)
    prefs.require_package(device, PACKAGE)
    package_info = device.shell("dumpsys", "package", PACKAGE)
    if not re.search(r"(?m)^\s*versionCode=201\b", package_info):
        raise RuntimeError("RikkaHub DataStore writer is only verified on version 3.3.4 (201)")
    original = read(device)
    if update(original, args.base_url, key, args.model) == original:
        print("RikkaHub: T3 provider matches")
        return 0
    if args.command == "plan":
        print("RikkaHub: would reconcile the T3 provider")
        return 3
    device.shell("am", "force-stop", PACKAGE)
    original = read(device)
    expected = update(original, args.base_url, key, args.model)
    with tempfile.NamedTemporaryFile(prefix="rikkahub-settings-", suffix=".pb", delete=False) as backup:
        backup.write(original)
        print(f"Private backup: {backup.name}")
    uid = prefs.app_uid(device, PACKAGE)
    pending = STORE + ".infra-nixcfg"
    try:
        prefs.push(device, pending, expected, uid, mode="600")
        deploy.root_shell(device, "mv", "-f", pending, STORE)
        if read(device) != expected:
            raise RuntimeError("RikkaHub DataStore did not match after writing")
    finally:
        if prefs.exists(device, pending):
            deploy.root_shell(device, "rm", "-f", pending)
    print("RikkaHub: T3 provider verified on disk")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, ValueError, IndexError) as error:
        sys.exit(f"error: {error}")
