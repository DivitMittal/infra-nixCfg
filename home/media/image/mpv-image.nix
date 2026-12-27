{pkgs, ...}: let
  inherit (pkgs.mpvScripts.mpv-image-viewer) detect-image image-positioning;

  imageExtensions = [
    "avif"
    "bmp"
    "gif"
    "heic"
    "heif"
    "jpeg"
    "jpg"
    "jxl"
    "png"
    "svg"
    "tif"
    "tiff"
    "webp"
  ];

  # Apply the image profile before window creation so images never flash a title bar
  extensionProfiles = builtins.listToAttrs (map (ext: {
      name = "extension.${ext}";
      value.profile = "image";
    })
    imageExtensions);
in {
  # Installed via xdg.configFile instead of programs.mpv.scripts because Darwin
  # uses stolendata-mpv (cask binary), which home-manager cannot wrap.
  xdg.configFile = {
    "mpv/scripts/${detect-image.scriptName}".source = "${detect-image}/share/mpv/scripts/${detect-image.scriptName}";
    "mpv/scripts/${image-positioning.scriptName}".source = "${image-positioning}/share/mpv/scripts/${image-positioning.scriptName}";
  };

  programs.mpv = {
    profiles =
      {
        image = {
          border = false;
          osc = false;
          osd-bar = false;
          image-display-duration = "inf";
          auto-window-resize = true;
          autofit-larger = "70%x70%";
          window-dragging = true;
          keep-open = true;
          loop-file = "inf";
          loop-playlist = "inf";
          sub-auto = "no";
          audio-file-auto = "no";
          video-aspect-override = "no";
          scale = "spline36";
          cscale = "spline36";
          dscale = "mitchell";
          correct-downscaling = true;
          sigmoid-upscaling = true;
        };
        non-image = {
          border = true;
          osc = true;
          osd-bar = true;
          keep-open = false;
          loop-file = "no";
          loop-playlist = "no";
          sub-auto = "exact";
          audio-file-auto = "exact";
        };
      }
      // extensionProfiles;

    scriptOpts = {
      detect_image = {
        command_on_first_image_loaded = "apply-profile image; enable-section image-viewer allow-vo-dragging+allow-hide-cursor";
        command_on_non_image_loaded = "apply-profile non-image; disable-section image-viewer; no-osd set video-pan-x 0; no-osd set video-pan-y 0; no-osd set video-zoom 0";
      };
      image_positioning = {
        drag_to_pan_margin = 50;
        drag_to_pan_move_if_full_view = false;
        cursor_centric_zoom_margin = 50;
        cursor_centric_zoom_auto_center = true;
        cursor_centric_zoom_dezoom_if_full_view = false;
      };
    };

    # Scoped to {image-viewer} so video bindings (e.g. n/i seek, Space pause) stay intact
    extraInput = ''
      SPACE {image-viewer} repeatable playlist-next
      alt+SPACE {image-viewer} repeatable playlist-prev
      LEFT {image-viewer} repeatable playlist-prev
      RIGHT {image-viewer} repeatable playlist-next

      MBTN_RIGHT {image-viewer} script-binding drag-to-pan
      WHEEL_UP {image-viewer} script-message cursor-centric-zoom 0.1
      WHEEL_DOWN {image-viewer} script-message cursor-centric-zoom -0.1

      = {image-viewer} add video-zoom 0.25
      + {image-viewer} add video-zoom 0.25
      - {image-viewer} add video-zoom -0.25; script-message reset-pan-if-visible
      0 {image-viewer} no-osd set video-pan-x 0; no-osd set video-pan-y 0; no-osd set video-zoom 0

      ctrl+down {image-viewer} repeatable script-message pan-image y -0.1 yes yes
      ctrl+up {image-viewer} repeatable script-message pan-image y +0.1 yes yes
      ctrl+right {image-viewer} repeatable script-message pan-image x -0.1 yes yes
      ctrl+left {image-viewer} repeatable script-message pan-image x +0.1 yes yes

      h {image-viewer} no-osd vf toggle hflip; show-text "Horizontal flip"
      v {image-viewer} no-osd vf toggle vflip; show-text "Vertical flip"
      r {image-viewer} script-message rotate-video 90; show-text "Clockwise rotation"
      R {image-viewer} script-message rotate-video -90; show-text "Counter-clockwise rotation"
      alt+r {image-viewer} no-osd set video-rotate 0; show-text "Reset rotation"

      a {image-viewer} cycle-values scale nearest spline36
      c {image-viewer} cycle icc-profile-auto
      S {image-viewer} screenshot window
    '';
  };
}
