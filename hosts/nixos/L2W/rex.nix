# Rex server for L2's Windows boot. Rex ships no Windows binary, so the server
# runs here in NixOS-WSL as a system service owned by vanee, and Windows reaches
# it through the `rex` shim in hosts/win/L2/main.nix. See docs/rex.md.
{
  config,
  inputs,
  ...
}: let
  user = config.wsl.defaultUser;
in {
  imports = [inputs.rex.nixosModules.default];

  services.rex = {
    enable = true;
    # Run as vanee rather than the module's `rex` system user, so sessions get
    # vanee's home, shell and tools. Unix socket only (/run/rex/server.sock).
    inherit user;
    group = "users";
    socketMode = "0600";
  };

  # Clients default to $XDG_RUNTIME_DIR/rex; point them at the system socket.
  environment.sessionVariables.REX_RUNTIME_DIR = "/run/rex";
}
