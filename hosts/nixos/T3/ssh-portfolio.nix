# `ssh divit@qezta.com`: the Qezta/ssh terminal portfolio as a k3s workload.
# The image is built by Nix and preloaded into k3s, so no registry is needed.
# An onion listener for the same Service is qezta-ssh in qezta-endpoints.nix.
# Typed through homelab.k3s (modules/hosts/nixos/k3s-apps.nix).
{
  inputs,
  pkgs,
  ...
}: let
  name = "ssh-portfolio";
  labels."app.kubernetes.io/name" = name;
  metadata = {inherit labels;};

  image = inputs.qezta-ssh.packages.${pkgs.stdenv.hostPlatform.system}.image;
  # The tag is the image's content hash, so every real change edits the
  # Deployment and rolls out a new pod.
  imageRef = "${image.imageName}:${image.imageTag}";

  # Within k3s's default NodePort range (30000-32767), so port 22 stays free
  # for T3's own sshd. Public access needs a router forward from WAN :22 to
  # T3:30022, which is deliberately not declared here.
  nodePort = 30022;
  containerPort = 23234;
in {
  # The app keeps its original AddOn name; renaming it would leave the old
  # AddOn's resources running (see `retired` in the module).
  homelab.k3s.apps.${name} = {
    namespace = "qezta-ssh";
    # Preloaded, and restarts k3s when it changes.
    images = [image];
    module.resources = {
      # The server's host key: clients pin it in known_hosts, so it must survive
      # pod replacement. The server generates it on first start.
      persistentVolumeClaims.host-key = {
        inherit metadata;
        spec = {
          accessModes = ["ReadWriteOnce"];
          storageClassName = "local-path";
          resources.requests.storage = "16Mi";
        };
      };

      deployments.${name} = {
        inherit metadata;
        spec = {
          replicas = 1;
          # Single ReadWriteOnce volume: never run two pods during a rollout.
          strategy.type = "Recreate";
          selector.matchLabels = labels;
          template = {
            metadata.labels = labels;
            spec = {
              automountServiceAccountToken = false;
              enableServiceLinks = false;
              # The image only exists in T3's containerd, and the host key lives
              # on T3's local-path volume.
              nodeSelector = {
                "kubernetes.io/hostname" = "t3";
                "homelab-role" = "services";
              };
              securityContext = {
                runAsNonRoot = true;
                runAsUser = 65532;
                runAsGroup = 65532;
                seccompProfile.type = "RuntimeDefault";
              };
              containers.${name} = {
                image = imageRef;
                imagePullPolicy = "Never";
                # A list keeps this order; an attrset would sort the names,
                # which changes the pod template and restarts the pod.
                env = [
                  {
                    name = "SSH_PORT";
                    value = toString containerPort;
                  }
                  {
                    # One level below the mount: the server chmods the key's
                    # directory to 0700, which only its owner may do. The
                    # local-path volume root belongs to root, but the server
                    # creates (and so owns) this subdirectory itself.
                    name = "SSH_HOST_KEY_PATH";
                    value = "/data/keys/ssh_host_ed25519_key";
                  }
                ];
                ports.ssh.containerPort = containerPort;
                securityContext = {
                  allowPrivilegeEscalation = false;
                  readOnlyRootFilesystem = true;
                  capabilities.drop = ["ALL"];
                };
                resources = {
                  requests = {
                    cpu = "10m";
                    memory = "32Mi";
                  };
                  limits = {
                    cpu = "500m";
                    memory = "128Mi";
                  };
                };
                volumeMounts."/data".name = "host-key";
                readinessProbe = {
                  tcpSocket.port = "ssh";
                  periodSeconds = 10;
                };
                livenessProbe = {
                  tcpSocket.port = "ssh";
                  initialDelaySeconds = 10;
                  periodSeconds = 30;
                };
              };
              volumes.host-key.persistentVolumeClaim.claimName = "host-key";
            };
          };
        };
      };

      services.${name} = {
        metadata =
          metadata
          // {
            # Tor hidden service qezta-ssh (below) forwards virtual port 22 to
            # this NodePort. No second Deployment: the pod is the only server.
            annotations = {
              "qezta.com/onion-service" = "qezta-ssh";
              "qezta.com/node-port" = toString nodePort;
            };
          };
        spec = {
          type = "NodePort";
          # Keep real client addresses in the server's connection log; the pod
          # only ever runs on T3, the advertised endpoint.
          externalTrafficPolicy = "Local";
          selector = labels;
          ports.ssh = {
            port = 22;
            targetPort = "ssh";
            inherit nodePort;
          };
        };
      };
    };
  };

  networking.firewall.allowedTCPPorts = [nodePort];

  # Same nodePort as the Service. Hidden services need no WAN forward; the
  # hostname is state, written under /var/lib/tor/onion/qezta-ssh/.
  services.tor = {
    enable = true;
    relay.onionServices.qezta-ssh = {
      version = 3;
      map = [
        {
          port = 22;
          target = {
            addr = "127.0.0.1";
            port = nodePort;
          };
        }
      ];
    };
  };

  topology.self.services.ssh-portfolio = {
    name = "SSH portfolio";
    info = "ssh -p ${toString nodePort} divit@T3.lan; onion in /var/lib/qezta-endpoints/endpoints.txt";
  };
}
