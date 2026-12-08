## spotifyd is librespot-based: Spotify refuses it audio keys
## (librespot#1649, "audio key error 0 1"). Playback goes through Soloist
## (aarch64-darwin) or Spotify.app (x86_64-darwin) instead.
_: {
  # programs.spotifyd = {
  #   enable = true;
  #   package = pkgs.spotifyd;
  #   settings = {
  #     global = {
  #       device_type = "computer";
  #       bitrate = 320;
  #       initial_volume = 100;
  #       volume_normalisation = false;
  #       normalisation_pregain = 0;
  #     };
  #   };
  # };
}
