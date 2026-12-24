#!/system/bin/sh
# KernelSU's own su shells have this directory in PATH.
[ ! -d /data/adb/ksu/bin ] || ln -sf /data/adb/modules/m1_exit/egress /data/adb/ksu/bin/egress
exec /system/bin/sh /data/adb/modules/m1_exit/egress boot
