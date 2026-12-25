#!/usr/bin/env bash
# Deploy a remote standalone Home Manager profile via deploy-rs.
#
#   utils/deploy_home.sh <host> [deploy-rs flags...]
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "usage: deploy-home <host> [deploy-rs flags...]" >&2
  exit 2
fi

host="$1"
shift

exec deploy ".#${host}-home" "$@"
