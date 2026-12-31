# Public manifests only: credentials must be injected separately at runtime.
# Typed through homelab.k3s (modules/hosts/nixos/k3s-apps.nix).
_: let
  labels = name: {"app.kubernetes.io/name" = name;};
  metadata = name: {labels = labels name;};

  # One replica, recreated on rollout: Redis's ReadWriteOnce volume must never
  # have two writers.
  deployment = name: spec: {
    metadata = metadata name;
    spec = {
      replicas = 1;
      strategy.type = "Recreate";
      selector.matchLabels = labels name;
      template = {
        metadata.labels = labels name;
        spec = {automountServiceAccountToken = false;} // spec;
      };
    };
  };
in {
  # Prevent a native instance from surviving the migration alongside the pods.
  services.rsshub.enable = false;

  homelab.k3s.apps.rsshub.module.resources = {
    persistentVolumeClaims.redis-data = {
      metadata = metadata "redis-data";
      spec = {
        accessModes = ["ReadWriteOnce"];
        storageClassName = "local-path";
        resources.requests.storage = "2Gi";
      };
    };

    deployments.redis = deployment "redis" {
      # local-path data belongs to T3; Redis cannot fail over to T2.
      nodeSelector = {
        "kubernetes.io/hostname" = "t3";
        "homelab-role" = "services";
      };
      containers.redis = {
        image = "docker.io/library/redis:7.4.12-alpine3.22";
        args = ["redis-server" "--appendonly" "yes" "--maxmemory" "192mb" "--maxmemory-policy" "allkeys-lru"];
        ports = [{containerPort = 6379;}];
        resources = {
          requests = {
            cpu = "50m";
            memory = "128Mi";
          };
          limits = {
            cpu = "500m";
            memory = "384Mi";
          };
        };
        volumeMounts."/data".name = "data";
        readinessProbe = {
          exec.command = ["redis-cli" "ping"];
          periodSeconds = 10;
        };
        livenessProbe = {
          exec.command = ["redis-cli" "ping"];
          initialDelaySeconds = 30;
          periodSeconds = 10;
        };
      };
      volumes.data.persistentVolumeClaim.claimName = "redis-data";
    };

    services.redis = {
      metadata = metadata "redis";
      spec = {
        selector = labels "redis";
        ports = [
          {
            port = 6379;
            targetPort = 6379;
          }
        ];
      };
    };

    deployments.rsshub = deployment "rsshub" {
      # Prefer the services node, but allow spare worker capacity on T2.
      affinity.nodeAffinity.preferredDuringSchedulingIgnoredDuringExecution = [
        {
          weight = 100;
          preference.matchExpressions = [
            {
              key = "homelab-role";
              operator = "In";
              values = ["services"];
            }
          ];
        }
      ];
      containers.rsshub = {
        # Upstream release v2026.11.16-8658.b4990a8, commit-specific image tag.
        image = "ghcr.io/diygod/rsshub:b4990a809138010275532fbab0efe8d55e2dc779";
        ports.http.containerPort = 1200;
        # A list keeps this order; an attrset would sort the names, which
        # changes the pod template and restarts the pod.
        env = [
          {
            name = "NODE_ENV";
            value = "production";
          }
          {
            name = "PORT";
            value = "1200";
          }
          {
            name = "LISTEN_INADDR_ANY";
            value = "true";
          }
          {
            name = "CACHE_TYPE";
            value = "redis";
          }
          {
            name = "REDIS_URL";
            value = "redis://redis:6379/";
          }
          {
            name = "CACHE_EXPIRE";
            value = "300";
          }
          {
            name = "CACHE_CONTENT_EXPIRE";
            value = "3600";
          }
        ];
        resources = {
          requests = {
            cpu = "100m";
            memory = "256Mi";
          };
          limits = {
            cpu = "1000m";
            memory = "768Mi";
          };
        };
        readinessProbe = {
          httpGet = {
            path = "/";
            port = "http";
          };
          periodSeconds = 10;
        };
        startupProbe = {
          httpGet = {
            path = "/";
            port = "http";
          };
          periodSeconds = 5;
          failureThreshold = 60;
        };
        livenessProbe = {
          httpGet = {
            path = "/";
            port = "http";
          };
          periodSeconds = 30;
        };
      };
    };

    services.rsshub = {
      metadata = metadata "rsshub";
      spec = {
        type = "NodePort";
        selector = labels "rsshub";
        # Preserve the T3 endpoint even when RSSHub is scheduled on T2.
        externalTrafficPolicy = "Cluster";
        ports = [
          {
            port = 1200;
            targetPort = "http";
            nodePort = 31200;
          }
        ];
      };
    };
  };

  topology.self.services.rsshub = {
    name = "RSSHub";
    info = "http://T3.lan:31200";
  };
}
