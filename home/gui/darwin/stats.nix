# Stats (package in misc.nix) installs its own updates by default. From the
# read-only Nix store that means a password prompt, a failed copy, and the app
# quitting without coming back. Updates come through Nix instead.
_: {
  targets.darwin.defaults."eu.exelban.Stats"."update-interval" = "Never";
}
