{
  lib,
  stdenv,
  fetchurl,
  _7zz,
  autoPatchelfHook,
  wrapGAppsHook4,
  dbus,
  gtk4,
  glib,
  gdk-pixbuf,
  pango,
  libadwaita,
  libpulseaudio,
  gst_all_1,
  libx11,
  libxtst,
  libxcomposite,
  libxrandr,
}: let
  inherit (stdenv.hostPlatform) system isDarwin isLinux;
  hashes = {
    x86_64-darwin = "8a70f962abb06b6aa1dff49a22148b11faaab7047f5df58f603313995ed9d520";
    aarch64-darwin = "6af867cb28c3ac30e12f50498dfb8315f461d39fbf2a3b3693d8a99fe2b2ccda";
    x86_64-linux = "67443980926585ed72cfa86dd441176b4f641863c16a18ba7272430174222ef8";
    aarch64-linux = "7884ffa72db2c2a385bfd9d47176e70539623086f92ce96c6d4a34974d53139b";
  };
  arch =
    if stdenv.hostPlatform.isAarch64
    then "arm64"
    else "x86_64";
  asset =
    if isDarwin
    then "macOS-${arch}.dmg"
    else "Linux-${arch}.tar.gz";
  version = "0.11.0";
in
  stdenv.mkDerivation {
    pname = "openuu";
    inherit version;
    src = fetchurl {
      url = "https://github.com/onekb/OpenUU/releases/download/v${version}/OpenUU-v${version}-${asset}";
      sha256 = hashes.${system};
    };
    sourceRoot = ".";
    unpackPhase = lib.optionalString isDarwin ''
      7zz x -snld "$src" '-ir!OpenUU.app'
    '';
    dontStrip = true;
    nativeBuildInputs =
      if isDarwin
      then [_7zz]
      else [autoPatchelfHook wrapGAppsHook4];
    buildInputs = lib.optionals isLinux ([
        stdenv.cc.cc.lib
        dbus
        gtk4
        glib
        gdk-pixbuf
        pango
        libadwaita
        libpulseaudio
      ]
      ++ (with gst_all_1; [gstreamer gst-plugins-base gst-plugins-good gst-plugins-bad gst-libav]));
    runtimeDependencies = lib.optionals isLinux [libx11 libxtst libxcomposite libxrandr];
    installPhase =
      ''
        runHook preInstall
      ''
      + (
        if isDarwin
        then ''
          mkdir -p "$out/Applications"
          cp -R "$(find . -name OpenUU.app -type d -print -quit)" "$out/Applications/"
          test -x "$out/Applications/OpenUU.app/Contents/MacOS/OpenUU"
        ''
        else ''
          mkdir -p "$out"
          cp -r bin share "$out/"
          substituteInPlace "$out/share/applications/openuu.desktop" \
            --replace-fail /usr/bin/openuu "$out/bin/openuu"
          mkdir -p "$out/share/gnome-shell/extensions"
          ln -s "$out"/share/openuu/gnome-extension/* "$out/share/gnome-shell/extensions/"
        ''
      )
      + ''
        runHook postInstall
      '';
    meta = {
      description = "Remote desktop and single-window streaming";
      homepage = "https://github.com/onekb/OpenUU";
      license = lib.licenses.mit;
      platforms = builtins.attrNames hashes;
    };
  }
