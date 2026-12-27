#!@runtimeShell@
set -eu

export WINEPREFIX="${WINEPREFIX:-${XDG_DATA_HOME:-$HOME/.local/share}/wineprefixes/soloist}"
export WINEDEBUG="${WINEDEBUG:--all}"
export MVK_CONFIG_LOG_LEVEL="${MVK_CONFIG_LOG_LEVEL:-0}"

to_win_path() {
  local p="$1"
  case "$p" in
  /*)
    mkdir -p "$p" 2>/dev/null || true
    printf 'Z:%s' "${p//\//\\}"
    ;;
  *)
    printf '%s' "$p"
    ;;
  esac
}

# Translate absolute Unix paths for --data-dir/-D and --cache-dir/-C so
# soloist.exe receives Wine Z:\ paths while keeping stdin (setup-api-key),
# stdout/stderr, and exit codes (e.g. 10 = expired) intact.
args=()
while [ "$#" -gt 0 ]; do
  case "$1" in
  -D | --data-dir | -C | --cache-dir)
    args+=("$1")
    shift
    if [ "$#" -gt 0 ]; then
      args+=("$(to_win_path "$1")")
      shift
    fi
    ;;
  --data-dir=*)
    args+=("--data-dir=$(to_win_path "${1#--data-dir=}")")
    shift
    ;;
  --cache-dir=*)
    args+=("--cache-dir=$(to_win_path "${1#--cache-dir=}")")
    shift
    ;;
  *)
    args+=("$1")
    shift
    ;;
  esac
done

exec "@wineBin@" "@out@/libexec/soloist/soloist.exe" "${args[@]}"
