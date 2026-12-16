#!/usr/bin/env bash
# Register a Mullvad WireGuard key, or print a relay's public peer.
# The account number is a file mode 600. The private key is written only to
# --out and is not printed. Encrypt that file into the secrets repo; do not
# commit it here.
set -euo pipefail

die() {
  printf '%s\n' "$1" >&2
  exit 1
}

usage() {
  cat <<'EOF'
usage: mullvad-wg register --account-file FILE [--out PATH]
       mullvad-wg relay HOSTNAME

register  POSTs a new key to api.mullvad.net/wg and writes the private key.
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
  body=$(jq -n --arg pubkey "$pub" '{pubkey: $pubkey}')
  resp=$(curl -fsS \
    -H "Authorization: Token ${account}" \
    -H 'Content-Type: application/json' \
    -d "$body" \
    https://api.mullvad.net/wg)
  umask 077
  printf '%s\n' "$priv" >"$out"
  printf '%s\n' "$resp" | jq -r '"address=\(.ipv4_address // .ip_address)\npubkey=\(.pubkey)"'
  printf 'private key written to %s\n' "$out" >&2
  ;;
relay)
  host=${1:-}
  [ -n "$host" ] || die "relay needs a hostname"
  curl -fsS https://api.mullvad.net/public/relays/wireguard/v1/ |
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
