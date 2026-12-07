# T3 owns the sessions that RexPocket on M1 can see. Preview.25 has no
# interactive CLI attach, so each local Rex terminal runs ordinary SSH.
{
  config,
  lib,
  pkgs,
  self,
  ...
}: let
  inherit (self.deploy) nodes;
  seed = name: host: opts:
    "seed " + lib.escapeShellArgs ([name host] ++ opts);
in {
  home.packages = [
    (pkgs.writeShellApplication {
      name = "rex-seed-ssh";
      runtimeInputs = [config.services.rex.package pkgs.jq pkgs.util-linux];
      text = ''
        # Serialize concurrent invocations, including those from a phone.
        exec 9>"$XDG_RUNTIME_DIR/rex-seed-ssh.lock"
        flock 9
        rex_local=(rex --autostart=false)
        labels=$("''${rex_local[@]}" ls --json | jq -r '.sessions[].label')
        seed() {
          local name=$1 host=$2 label
          shift 2
          while IFS= read -r label; do
            [[ $label != "$name" ]] || return 0
          done <<< "$labels"
          "''${rex_local[@]}" new "$name" --cwd "$HOME" --shell=none -- \
            ${lib.getExe' pkgs.openssh "ssh"} -t -i "$HOME/.ssh/agenix/id_ed25519" \
            -l ${lib.escapeShellArg config.home.username} "$@" -- "$host"
        }
        ${seed "L1" "192.168.2.4" []}
        ${seed "T2" nodes.T2.hostname []}
        ${seed "VPS0" nodes.VPS0.hostname []}
        ${seed "VPS1" nodes.VPS1.hostname nodes."VPS1-home".profiles.home.sshOpts}
        ${seed "VPS2" nodes.VPS2.hostname []}
      '';
    })
  ];
}
