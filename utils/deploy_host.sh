#!/usr/bin/env bash
# Narrow deploy-rs entry point: publish only for a successful, real switch
# of the named physical system. Use raw deploy for other modes or overrides.
set -eu
source "$(dirname "${BASH_SOURCE[0]}")/host_card.sh"
case ${1-} in
T2 | T3) host=$1 ;;
*)
  echo 'usage: deploy-host {T2|T3}' >&2
  exit 2
  ;;
esac
[[ $# == 1 ]] || {
  echo 'deploy-host takes exactly one node name' >&2
  exit 2
}
rev=$(card_revision)
deploy ".#$host"
card_publish "$host" "$rev" host || echo 'warning: could not publish host card' >&2
