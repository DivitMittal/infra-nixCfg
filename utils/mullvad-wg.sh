#!/usr/bin/env bash
# Register a Mullvad WireGuard key, or print a relay's public peer.
# The account number is a file mode 600. The private key is written only to
# --out and is not printed. Encrypt that file into the secrets repo; do not
# commit it here.
#
# Registration follows the current app API: POST /auth/v1/token with the
# account number, then POST /accounts/v1/devices with the WireGuard public
# key. The retired /wg form endpoint is not used.
# MULLVAD_API_BASE overrides the origin (default https://api.mullvad.net).
set -euo pipefail

die() {
  printf '%s\n' "$1" >&2
  exit 1
}

usage() {
  cat <<'EOF'
usage: mullvad-wg register --account-file FILE [--out PATH]
       mullvad-wg relay HOSTNAME

register  Creates a device on api.mullvad.net and writes the private key.
relay     Prints the public key and endpoints for one hostname from the
          public relay list. WireGuard port is 51820.
EOF
}

mode_ok() {
  local mode
  mode=$(stat -c '%a' "$1" 2>/dev/null || stat -f '%OLp' "$1")
  case "$mode" in
  *00) return 0 ;;
  *) return 1 ;;
  esac
}

api=${MULLVAD_API_BASE:-https://api.mullvad.net}
api=${api%/}

cmd=${1:-}
shift || true
account_file=
out=./mullvad.wg-private

while [ $# -gt 0 ]; do
  case "$1" in
  --account-file)
    account_file=$2
    shift 2
    ;;
  --out)
    out=$2
    shift 2
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    break
    ;;
  esac
done

case "$cmd" in
register)
  [ -n "$account_file" ] || die "register needs --account-file"
  [ -f "$account_file" ] || die "account file not found"
  mode_ok "$account_file" || die "account file must not be group- or world-readable"
  [ ! -e "$out" ] || die "refusing to overwrite $out"
  account=$(tr -d '[:space:]' <"$account_file")
  [ -n "$account" ] || die "account file is empty"
  priv=$(wg genkey)
  pub=$(printf '%s\n' "$priv" | wg pubkey)
  ok=0
  cleanup() {
    status=$?
    if [ "$ok" != 1 ]; then
      rm -f "$out"
    fi
    exit "$status"
  }
  trap cleanup EXIT
  umask 077
  printf '%s\n' "$priv" >"$out"
  token_body=$(jq -n --arg account_number "$account" '{account_number: $account_number}')
  token_resp=$(curl --fail-with-body -sS -X POST \
    -H 'Content-Type: application/json' \
    -H 'Accept: application/json' \
    -d "$token_body" \
    "$api/auth/v1/token") || {
      printf '%s\n' "$token_resp" >&2
      die "Mullvad rejected the account number"
    }
  token=$(printf '%s\n' "$token_resp" | jq -er '.access_token')
  unset token_resp token_body account
  device_body=$(jq -n --arg pubkey "$pub" '{pubkey: $pubkey, hijack_dns: false}')
  device=$(curl --fail-with-body -sS -X POST \
    -H "Authorization: Bearer ${token}" \
    -H 'Content-Type: application/json' \
    -H 'Accept: application/json' \
    -d "$device_body" \
    "$api/accounts/v1/devices") || {
      printf '%s\n' "$device" >&2
      die "Mullvad rejected the device"
    }
  unset token device_body
  ok=1
  printf '%s\n' "$device" | jq -er '"address=\(.ipv4_address)\naddress6=\(.ipv6_address)\npubkey=\(.pubkey)\nname=\(.name)\nid=\(.id)"'
  printf 'private key written to %s\n' "$out" >&2
  ;;
relay)
  host=${1:-}
  [ -n "$host" ] || die "relay needs a hostname"
  curl -fsS "$api/public/relays/wireguard/v1/" |
    jq -er --arg host "$host" '
        [.countries[].cities[].relays[] | select(.hostname == $host)][0]
        | if . == null then error("relay not found: " + $host) else
            "publicKey=\(.public_key)\nendpoint=\(.ipv4_addr_in):51820\nendpoint6=[\(.ipv6_addr_in)]:51820"
          end
      '
  ;;
"" | -h | --help) usage ;;
*)
  die "unknown command: $cmd"
  ;;
esac
