_: {
  imports = [../_homelab/k3s.nix];

  services.k3s = {
    role = "server";
    nodeName = "t3";
    nodeLabel = ["homelab-role=services"];
    # One server with SQLite: intentionally non-HA, no embedded etcd.
    clusterInit = false;
    extraFlags = ["--tls-san=T3.lan"];
    # NodePort is sufficient; avoid reserving host ports 80/443 for Traefik.
    disable = ["traefik" "servicelb"];
    # T3 has 32 GB. systemReserved stays 512 MiB: that already leaves pods
    # the room this reservation was lowered to protect.
    extraKubeletConfig.systemReserved = {
      cpu = "500m";
      memory = "512Mi";
    };
  };
  networking.firewall.allowedTCPPorts = [6443];
}
