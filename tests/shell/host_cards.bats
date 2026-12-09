#!/usr/bin/env bats
# No live deployment, phone, or synced directory is used by this suite.
setup() {
  load helpers
  setup_sandbox
  init_repo
  cd "$REPO"
  stub hostname 'echo L1'
  stub uname 'echo Darwin'
  stub_sudo
  stub darwin-rebuild
  stub deploy
  cards="$HOME/Sync/HostCards"
}

@test "successful local switch records actual commit and UTC completion time" {
  run bash "$UTILS/hosts_rebuild.sh"
  [ "$status" -eq 0 ]
  grep -Fx "revision=$(git rev-parse HEAD)" "$cards/L1.txt"
  grep -Ex 'last_success=[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z' "$cards/L1.txt"
}

@test "remote deploy records target and does not claim dirty checkout was clean" {
  echo '# tracked change' >>flake.nix
  run bash "$UTILS/deploy_host.sh" T3
  [ "$status" -eq 0 ]
  assert_logged 'deploy .#T3'
  grep -Fx "revision=$(git rev-parse HEAD)-dirty" "$cards/T3.txt"
  [ ! -e "$cards/L1.txt" ]
}

@test "failed deployment leaves previous successful record untouched" {
  mkdir -p "$cards"
  echo original >"$cards/T3.txt"
  stub deploy 'exit 7'
  run bash "$UTILS/deploy_host.sh" T3
  [ "$status" -eq 7 ]
  [ "$(cat "$cards/T3.txt")" = original ]
}

@test "deploy-host rejects ambiguous targets and dry activations before deploying" {
  run bash "$UTILS/deploy_host.sh" '../T3'
  [ "$status" -ne 0 ]
  run bash "$UTILS/deploy_host.sh" T3 --dry-activate
  [ "$status" -ne 0 ]
  refute_logged 'deploy .#'
  [ ! -e "$cards" ]
}

@test "publication failure does not turn a successful switch into a failure" {
  mkdir -p "$HOME/Sync"
  touch "$cards"
  run bash "$UTILS/deploy_host.sh" T2
  [ "$status" -eq 0 ]
  assert_output_contains 'warning'
  [ -f "$cards" ]
}
