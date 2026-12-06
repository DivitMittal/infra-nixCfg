# HMA-OSS config, enforced on /data/misc/hide_my_applist_*/config.json by `m1-ksu apply`.
# hma-oss.json is the app's own export format (Settings > Backup), minus configVersion,
# which is kept from the device. It started as the "Meow v10.1" preset import. To change
# it: edit in the app, then re-export with
#   adb shell su -c 'cat /data/misc/hide_my_applist_*/config.json' | jq -S 'del(.configVersion)' > hma-oss.json
# Every top-level key is enforced; `scope` entries not listed here are removed.
# The HMA service watches the file and reloads it live.
builtins.fromJSON (builtins.readFile ./hma-oss.json)
