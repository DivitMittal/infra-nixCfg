{
  config,
  inputs,
  ...
}: {
  imports = [
    inputs.firefox-nixCfg.homeManagerModules.default
    # Secure-container hosts. The list stays in the private repo.
    inputs.infra-nixCfg-secrets.homeManagerConfigurations.firefoxContainers
  ];

  programs.firefox-nixCfg = {
    enable = true;
    enableTridactyl = true;
    enableWebHID = true;
  };

  # jcode's browser bridge (admin consoles etc.). Force-installed from the
  # signed xpi that `jcode browser setup` drops in ~/.jcode/browser, since the
  # interactive install prompt never reaches Nix-managed Firefox profiles.
  #
  # Passkeys need no extension: KeeForge (macOS credential provider) and PassKeeZ
  # (Linux /dev/uhid authenticator) both answer WebAuthn natively, and
  # KeePassXC-Browser would intercept those requests ahead of them.
  programs.firefox.policies.ExtensionSettings = {
    "browser-agent-bridge@1jehuang.github.io" = {
      installation_mode = "force_installed";
      install_url = "file://${config.home.homeDirectory}/.jcode/browser/browser-agent-bridge.xpi";
    };
  };
}
