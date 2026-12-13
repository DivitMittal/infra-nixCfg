{
  config,
  inputs,
  ...
}: {
  # zk (and Taskwarrior, switched off) come from the PKMS repo.
  imports = [inputs.PKMS.homeManagerModules.tty];

  programs.zk.settings.extra.author = "${config.hostSpec.userFullName}";
}
