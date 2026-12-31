# Raw paths System App Nuker hides at boot (its raw_whiteouts.txt), for ColorOS preinstalls
# that live outside normal app dirs: del-app folders that reinstall user apps after a reset.
# `m1-ksu apply` writes the list and runs nuke.sh; reboot to apply.
# Removing an entry unhides the path (del-app apps then reinstall only after a reset).
[
  # Lock Screen Magazine, HeyTap Documents and YouTube Music installers. The first two are
  # also in uninstall.nix; YouTube Music stays installed, this only stops a reset reinstall.
  "/my_stock/del-app/Pictorial"
  "/my_stock/del-app/OplusDocumentsReader"
  "/my_product/del-app-pre/YTMusic_del"
  # Not /my_stock/opex/Omoji.opex: ColorOS loop-mounts opex images before App Nuker's
  # whiteouts apply, so hiding it has no effect (Omoji stays in disable.nix).
]
