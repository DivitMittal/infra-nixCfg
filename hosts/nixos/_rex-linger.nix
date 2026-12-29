# Lingering keeps the personal Rex user service (home/tty/_rex-server.nix) and its
# sessions alive after SSH logouts. T2/T3 already get this via agents.nix.
{config, ...}: {
  users.users."${config.hostSpec.username}".linger = true;
}
