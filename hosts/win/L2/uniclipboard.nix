## UniClipboard (Unic v2) on L2's Windows boot, joining the desk's shared
## clipboard (home/tools/hid/uniclipboard.nix). `unic service` registers a
## login entry pinned to one install path, so ./desk.nix gives unicd a login
## task instead.
{
  self,
  config,
  pkgs,
  ...
}: let
  source = (pkgs.callPackage (self + "/pkgs/_sources/generated.nix") {}).uniclipboard-cli-x86_64-windows;
  # npm-style tarball: package/bin/{unic,unicd}.exe.
  package = pkgs.runCommand "uniclipboard-cli-windows-${source.version}" {} ''
    mkdir -p $out/bin
    tar -xzf ${source.src} --strip-components=2 -C $out/bin package/bin/unic.exe package/bin/unicd.exe
  '';
  directory = "C:\\Users\\${config.win.user.name}\\AppData\\Local\\uniclipboard";
in {
  # Lands in %LOCALAPPDATA%\uniclipboard\bin, which nix-win adds to the user
  # PATH so `unic device add` works from any terminal.
  win.packages.uniclipboard.package = package;

  desk.daemons.UniClipboard = {
    # unicd runs in the foreground and holds the network sockets itself.
    executable = "${directory}\\bin\\unicd.exe";
    log = "${directory}\\daemon.log";
    processes = ["unicd" "uniclip" "uniclipd"];
  };
}
