# Custom ringtone and notification sound. Tracks are pinned by hash and built
# into the store (copyrighted audio stays out of this public repo: seed it once
# with `nix-store --add-fixed sha256 FILE`). `<prefix>-sounds` pushes them to
# shared storage, waits for MediaStore to index them and points the system
# sound settings at the resulting content URIs. Idempotent.
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.extensions.sounds;
  inherit (config.extensions) prefix;

  slot = kind:
    types.submodule {
      options = {
        source = mkOption {
          type = types.package;
          description = "Audio file for the ${kind} (e.g. a pkgs.requireFile pin).";
        };
        name = mkOption {
          type = types.str;
          description = "Basename on the device; also the title the picker shows.";
        };
        start = mkOption {
          type = types.nullOr types.float;
          default = null;
          description = "Trim start in seconds; null keeps the file untouched (lossless copy).";
        };
        duration = mkOption {
          type = types.float;
          default = 3.0;
          description = "Clip length in seconds when `start` is set.";
        };
        fadeOut = mkOption {
          type = types.float;
          default = 0.4;
          description = "Fade-out length at the end of a trimmed clip.";
        };
      };
    };

  # Trimmed clips stay FLAC at the source's sample format.
  render = kind: s:
    if s.start == null
    then
      pkgs.runCommand "${prefix}-${kind}-${s.name}" {} ''
        cp ${s.source} "$out"
      ''
    else
      pkgs.runCommand "${prefix}-${kind}-${s.name}" {nativeBuildInputs = [pkgs.ffmpeg-headless];} ''
        ffmpeg -nostdin -loglevel error -ss ${toString s.start} -t ${toString s.duration} \
          -i ${s.source} -map_metadata -1 -metadata title=${lib.escapeShellArg s.name} \
          -af "loudnorm=I=-14:TP=-1,afade=t=out:st=${toString (s.duration - s.fadeOut)}:d=${toString s.fadeOut}" \
          -c:a flac -ar 48000 -f flac "$out"
      '';

  ringtone = render "ringtone" cfg.ringtone;
  notification = render "notification" cfg.notification;
in {
  options.extensions.sounds = {
    enable = mkEnableOption "a declarative ringtone and notification sound";
    ringtone = mkOption {type = slot "ringtone";};
    notification = mkOption {type = slot "notification";};
    ringtoneKeys = mkOption {
      type = types.listOf types.str;
      default = ["ringtone" "ringtone_sim2"];
      description = "`settings system` keys set to the ringtone URI (add OEM-specific ones here).";
    };
    notificationKeys = mkOption {
      type = types.listOf types.str;
      default = ["notification_sound"];
      description = "`settings system` keys set to the notification URI.";
    };
  };

  config = mkIf cfg.enable {
    extensions.packages."${prefix}-sounds" = pkgs.writeShellApplication {
      name = "${prefix}-sounds";
      runtimeInputs = [pkgs.android-tools pkgs.coreutils pkgs.gnugrep pkgs.gnused];
      text = ''
        usage() { echo "usage: ${prefix}-sounds --serial SERIAL {plan|apply}" >&2; exit 2; }
        serial="" action=""
        while [ $# -gt 0 ]; do
          case "$1" in
            --serial) serial="$2"; shift 2 ;;
            plan|apply) action="$1"; shift ;;
            *) usage ;;
          esac
        done
        [ -n "$serial" ] && [ -n "$action" ] || usage
        sh() { adb -s "$serial" shell "$@" | tr -d '\r'; }

        # Resolve a pushed file to its MediaStore URI, indexing it if needed.
        uri() {
          local path="$1" id="" i
          for i in $(seq 1 20); do
            id=$(sh "content query --uri content://media/external/audio/media --projection _id --where \"_data='$path'\"" \
              | sed -n 's/.*_id=\([0-9]*\).*/\1/p' | head -n1 || true)
            [ -n "$id" ] && break
            [ "$i" = 1 ] && sh "am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d 'file://$path'" >/dev/null
            sleep 0.5
          done
          [ -n "$id" ] || { echo "MediaStore never indexed $path" >&2; exit 1; }
          echo "content://media/external_primary/audio/media/$id"
        }

        converge() { # kind src dir name keys...
          local kind="$1" src="$2" dir="$3" name="$4"; shift 4
          local path="/storage/emulated/0/$dir/$name.flac" want have key u
          want=$(sha256sum "$src" | cut -d' ' -f1)
          have=$(sh "sha256sum '$path' 2>/dev/null || true" | cut -d' ' -f1)
          if [ "$want" != "$have" ]; then
            echo "$kind: push $path"
            if [ "$action" = apply ]; then
              sh "mkdir -p '/storage/emulated/0/$dir'"
              adb -s "$serial" push "$src" "$path" >/dev/null
            fi
          fi
          [ "$action" = apply ] || { echo "$kind: would set $*"; return; }
          u=$(uri "$path")
          for key in "$@"; do
            have=$(sh "settings get system $key")
            if [ "$have" != "$u" ]; then
              echo "$kind: $key = $u"
              sh "settings put system $key '$u'"
            fi
          done
        }

        converge ringtone ${ringtone} Ringtones ${lib.escapeShellArg cfg.ringtone.name} ${lib.escapeShellArgs cfg.ringtoneKeys}
        converge notification ${notification} Notifications ${lib.escapeShellArg cfg.notification.name} ${lib.escapeShellArgs cfg.notificationKeys}
      '';
    };
  };
}
