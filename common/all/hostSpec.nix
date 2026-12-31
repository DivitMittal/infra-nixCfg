{inputs, ...}: {
  imports = [inputs.secrets.modules.hostSpec];

  hostSpec = {
    inherit (inputs.secrets.user) username userFullName handle email;
  };
}
