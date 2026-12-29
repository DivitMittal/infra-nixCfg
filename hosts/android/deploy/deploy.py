"""Run one Android device's declarative steps in order.

Domain tools stay available on their own. This sequences the steps that are
safe to repeat: settings, root modules, apps, and shared-storage payloads.
It skips tools that need a secret, a recovery boot, or that restart the home
app. Plan is the default and writes nothing. Exit 3 means at least one step
still has pending changes and every step succeeded.
"""

import argparse
import shlex
import subprocess
import sys

PENDING = 3

# name, plan argv, apply argv. Included only when that package exists.
# KOReader apply stops if the reader is open, so the bundle step only verifies.
STEPS = {
    "M1": [
        ("android", ["plan"], ["switch"]),
        ("ksu", ["plan"], ["apply"]),
        ("keyboard", ["plan"], ["apply"]),
        ("accessibility", ["plan"], ["apply"]),
        ("aera-theme", ["plan"], ["apply"]),
        ("syncthing", ["plan"], ["apply", "--pair-local", "L1"]),
        ("rexpocket", ["plan"], ["apply"]),
        ("enforcedoze", ["plan"], ["apply"]),
        ("vector", ["plan"], ["apply"]),
        ("titanium", ["plan"], ["verify"]),
        ("nexfusion", ["plan"], ["apply"]),
        ("morphe", ["plan"], ["apply"]),
        ("koreader", ["--verify"], ["--verify"]),
    ],
    "B1": [
        ("device", ["plan"], ["apply"]),
        ("magisk", ["plan"], ["apply"]),
        ("keyboard", ["plan"], ["apply"]),
        ("syncthing", ["plan"], ["apply", "--pair-local", "L1"]),
        ("koreader", ["--verify"], ["--verify"]),
    ],
    "E1": [
        ("android", ["plan"], ["switch"]),
    ],
}


def command_list(device, mode, tools):
    steps = []
    for name, plan, apply in STEPS[device]:
        if name not in tools:
            continue
        steps.append((name, [tools[name], *(apply if mode == "apply" else plan)]))
    return steps


def android_argv(tool, device, mode, serial, flake):
    operation = "plan" if mode == "plan" else "switch"
    return [tool, operation, "--flake", f"{flake}#{device}", "--serial", serial]


def run(device, mode, serial, flake, tools, execute):
    print(f"{device} {mode} serial={serial}", flush=True)
    worst = 0
    for name, argv in command_list(device, mode, tools):
        if name == "android":
            argv = android_argv(tools["android"], device, mode, serial, flake)
        else:
            argv = [*argv, "--serial", serial]
        print(f"\n== {name} ==\n{' '.join(shlex.quote(arg) for arg in argv)}", flush=True)
        result = execute(argv)
        print(f"== {name} exit {result} ==", flush=True)
        if result not in (0, PENDING):
            return result
        worst = max(worst, result)
    return worst


def parse_tools(items):
    tools = {}
    for item in items:
        name, separator, path = item.partition("=")
        if not separator or not name or not path:
            raise ValueError(f"tool entry must be name=path: {item}")
        tools[name] = path
    return tools


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--device", required=True, choices=sorted(STEPS))
    parser.add_argument("--serial", required=True)
    parser.add_argument("--with-sounds", action="store_true", help="M1 only: include private FLAC-based notification sounds")
    parser.add_argument("--flake", default=".")
    parser.add_argument("--tool", action="append", default=[], metavar="NAME=PATH")
    parser.add_argument("mode", nargs="?", choices=("plan", "apply"), default="plan")
    args = parser.parse_args(argv)
    if not args.flake or args.flake.startswith("-") or "#" in args.flake:
        parser.error("--flake must be a flake reference without a fragment")
    try:
        tools = parse_tools(args.tool)
    except ValueError as error:
        parser.error(str(error))
    missing = [name for name, *_rest in STEPS[args.device] if name not in tools]
    if missing:
        parser.error("missing tools: " + ", ".join(missing))
    if args.with_sounds and args.device != "M1":
        parser.error("--with-sounds is only available for M1")

    def execute(cmd):
        return subprocess.run(cmd).returncode

    result = run(args.device, args.mode, args.serial, args.flake, tools, execute)
    if args.with_sounds and result in (0, PENDING):
        sound = execute(["nix", "run", f"{args.flake}#m1-sounds", "--",
                         "--serial", args.serial, args.mode])
        return sound or result
    return result


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, subprocess.CalledProcessError) as error:
        print(f"error: {error}", file=sys.stderr)
        sys.exit(1)
