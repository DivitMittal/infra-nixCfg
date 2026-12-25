## Distributed Nix builds from L1 to the home-lab NixOS boxes (T2, T3, T1).
##
## Offloads x86_64-linux / aarch64-linux / i686-linux builds over wired LAN so
## L1's 16 GB RAM and thermals aren't choked by Linux/cross builds.
## T2/T3/T1 all authorize the same shared ed25519 key (hosts/nixos/_homelab/base.nix),
## and nix-daemon (root) connects by IP with pinned ed25519 host keys so builds
## never stall on interactive host-key prompts.
##
## ASL1 imports this directory too; gated to L1.
{
  config,
  lib,
  ...
}: let
  sshKey = "${config.hostSpec.home}/.ssh/agenix/id_ed25519";
  shared = {
    protocol = "ssh-ng";
    sshUser = "root";
    inherit sshKey;
    systems = ["x86_64-linux" "aarch64-linux" "i686-linux"];
    supportedFeatures = ["benchmark" "big-parallel"];
  };
in {
  config = lib.mkIf (config.hostSpec.hostName == "L1") {
    nix = {
      distributedBuilds = true;
      settings = {
        builders-use-substitutes = true;
        # Leave 4 of L1's 16 threads free for WindowServer/audio/UI during local builds.
        cores = 12;
      };
      buildMachines = [
        (shared
          // {
            hostName = "192.168.2.171"; # T2 (highest-spec t640)
            maxJobs = 8;
            speedFactor = 4;
            publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUx1SkZxS1lRanpMWU9wZ2VEcEVCRW1WNU5BMExxMVorVlZqY2puK3BEelk=";
          })
        (shared
          // {
            hostName = "192.168.2.8"; # T3 (medium-spec t640, attic host)
            maxJobs = 4;
            speedFactor = 2;
            publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUJHRzJ2UmxWaUZUZ3laOVh1aEsxdnJuZnFGSHlYRkZVcWhRU1ptb3FjQjY=";
          })
        (shared
          // {
            hostName = "192.168.2.3"; # T1 (4 cores / 5.7 GiB, always-on fallback)
            maxJobs = 4;
            speedFactor = 1;
            publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUR4WXFrZXM4TWprWjlOUUNxc2d5QkI2d2Rxc3lqSWxOZENLMHdRYWFzWDk=";
          })
      ];
    };

    # Fail fast (2s) when a powered-off builder (e.g. T2/T3) is unreachable so
    # nix-daemon falls through to the next builder or local build right away.
    environment.etc."ssh/ssh_config.d/100-nix-builders.conf".text = ''
      Host 192.168.2.171 192.168.2.8 192.168.2.3
        ConnectTimeout 2
        ConnectionAttempts 1
        ServerAliveInterval 15
        ServerAliveCountMax 2
    '';
  };
}
