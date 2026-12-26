#!/usr/bin/env bash
# Temporary: same tree and same self, only the resolver of the ten flakes differs.
set -euo pipefail
master=8052955405e9a87f84b23a5d5a3e20cc361b8863
expr() {
  cat <<NIX
let
  f = builtins.getFlake "git+file://$PWD?rev=$(git rev-parse HEAD)&shallow=1";
  m = builtins.getFlake "github:DivitMittal/infra-nixCfg/$master";
  names = ["PKMS" "TLTR" "ai-nixCfg" "android-kvm" "audio-res-switcher" "firefox-nixCfg" "hammerspoon-nix" "nix-android-extensions" "term-nixCfg" "tidalcycles-nix"];
  old = builtins.listToAttrs (map (name: {inherit name; value = m.inputs.\${name};}) names);
  outputs = (import "\${f}/flake.nix").outputs (f.inputs // $1 // {self = result;});
  result = f // outputs;
in result.$ATTR.drvPath
NIX
}
run() { nix eval --impure --raw --accept-flake-config --no-eval-cache --expr "$(expr "$1")"; }
run '{}' > /dev/null; run old > /dev/null # fetch everything first
for i in 1 2; do
  s=$(date +%s%N); a=$(run '{}' 2>/dev/null); e=$(date +%s%N); echo "TIME tack $(((e - s) / 1000000)) $ATTR"
  s=$(date +%s%N); b=$(run old 2>/dev/null); e=$(date +%s%N); echo "TIME lock $(((e - s) / 1000000)) $ATTR"
done
echo "TACK $a"; echo "LOCK $b"
if [ "$a" = "$b" ]; then echo "PARITY same $ATTR"; else echo "PARITY DIFF $ATTR"; exit 1; fi
