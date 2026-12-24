SKIPMOUNT=true
for file in egress service.sh uninstall.sh sing-box; do
  set_perm "$MODPATH/$file" 0 0 0755
done
