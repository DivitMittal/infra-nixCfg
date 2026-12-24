{
  config,
  inputs,
  ...
}: {
  # PKMS supplies the terminal tools. Vault data stays outside the store.
  imports = [inputs.PKMS.homeManagerModules.tty];

  pkms.jobs = {
    enable = config.hostSpec.hostName == "L1";
    file = "${config.home.homeDirectory}/Sync/Vaults/Main/org/jobs.org";
  };

  programs.zk.settings.extra.author = "${config.hostSpec.userFullName}";
}
