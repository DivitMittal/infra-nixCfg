# Per-app exits for the m1_exit KernelSU module. Each list holds user-0 package
# names. A package may appear in one list only. Unlisted apps never enter the
# TUN, so they keep Android, MultiRoute and Shellscaled routing unchanged.
# A provider only routes apps once its private profile has been provisioned
# with `nix run .#m1-exit-provision`. Unprovisioned providers are left out.
{
  warp = ["io.github.jqssun.helium"];
  proton = [];
  mullvad = [];
}
