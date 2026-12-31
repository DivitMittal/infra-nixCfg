#!/usr/bin/env bats
# Host card publication by rebuild and deploy-host workflows.

setup() {
  load helpers
  setup_sandbox
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  init_repo
  cd "$REPO"
  stub hostname 'echo L1'
  stub_sudo
  CARD="$HOME/Sync/HostCards"
}

assert_card() {
  local file="$CARD/$1.txt" rev
  rev="$(git rev-parse HEAD)$3"
  grep -qx "host=$1" "$file"
  grep -qx "revision=$rev" "$file"
  grep -qx "profile=$2" "$file"
  grep -Eqx 'last_success=[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z' "$file"
  [ "$(wc -l <"$file")" -eq 4 ]
}

@test "hts publishes the L1 card after a successful local switch" {
  stub uname 'echo Darwin'
  stub darwin-rebuild
  run bash "$UTILS/hosts_rebuild.sh" --show-trace
  [ "$status" -eq 0 ]
  assert_card L1 host ""
}

@test "hms records a dirty tracked checkout" {
  stub home-manager
  echo changed >flake.nix
  run bash "$UTILS/home_rebuild.sh"
  [ "$status" -eq 0 ]
  assert_card L1 home -dirty
}

@test "rebuild failure or non-standard flags publish nothing" {
  stub home-manager 'exit 3'
  run bash "$UTILS/home_rebuild.sh"
  stub home-manager
  run bash "$UTILS/home_rebuild.sh" --impure
  [ ! -e "$CARD/L1.txt" ]
}

@test "cards are only published from L1" {
  stub hostname 'echo T2'
  stub home-manager
  run bash "$UTILS/home_rebuild.sh"
  [ ! -e "$CARD/T2.txt" ]
}

@test "deploy-host deploys a supported physical host and publishes it" {
  stub deploy
  run bash "$UTILS/deploy_host.sh" T3
  [ "$status" -eq 0 ]
  assert_logged "deploy .#T3"
  assert_card T3 host ""
}

@test "deploy-host does not publish failed or unsupported deployments" {
  stub deploy 'exit 7'
  run bash "$UTILS/deploy_host.sh" T2
  [ "$status" -eq 7 ]
  run bash "$UTILS/deploy_host.sh" T2 --dry-activate
  [ "$status" -eq 2 ]
  run bash "$UTILS/deploy_host.sh" VPS1
  [ "$status" -eq 2 ]
  [ ! -e "$CARD/T2.txt" ]
  [ ! -e "$CARD/VPS1.txt" ]
}

@test "card failure does not change deploy success" {
  stub deploy
  mkdir -p "$CARD/T2.txt"
  run bash "$UTILS/deploy_host.sh" T2
  [ "$status" -eq 0 ]
  assert_output_contains "could not publish host card"
}
