#!/system/bin/sh
# Android's boot receiver must see a real file, not a /nix/store symlink.
set -eu
umask 077
base=/data/data/com.termux.launcher.nix/files
state="$base/home/.local/state/syncthing"
# Never generate a replacement device ID if the migration hasn't run.
for file in cert.pem key.pem config.xml; do
  [ -s "$state/$file" ] || exit 1
done
# Wait for shared storage after unlock. Don't sync into an unmounted directory.
while [ ! -d /storage/emulated/0/Sync/.stfolder ]; do
  /system/bin/sleep 10
done
exec "$base/usr/bin/login" @syncthing@ serve --home="$state" --no-browser --no-upgrade --log-file=default
