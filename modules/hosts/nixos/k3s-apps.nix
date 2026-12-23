# Typed k3s workloads, one k3s AddOn per app.
#
# Each `homelab.k3s.apps.<name>` is a nixidy application (typed Kubernetes
# resources, Helm releases, YAML imports) rendered at evaluation time and
# written to services.k3s.manifests.<name>. nixidy is only a library here: k3s's
# deploy controller applies the result, not Argo CD, so the manifests still
# ship inside the system closure and deploy-rs stays the one apply path.
#
# Lifecycle, as the k3s deploy controller implements it:
#   - Removing a resource from an app prunes it on the next apply (the
#     controller owns everything an AddOn created).
#   - Removing a whole app does NOT delete anything. Move its name to
#     `retired` instead: the module keeps an empty manifest under that name
#     and passes it to `--disable`, which makes k3s delete every resource the
#     AddOn created, then the manifest and the AddOn itself. That includes
#     PersistentVolumeClaims, so local-path data goes with them.
#   - `deploy .#T3 --dry-activate` prints a server-side diff of every app and
#     the AddOns that would be deleted, without changing the cluster.
#
# Explicit import only (see hosts/nixos/T3/k3s.nix).
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.homelab.k3s;
  apps = lib.filterAttrs (_: app: app.enable) cfg.apps;

  # k3s's own packaged manifests: retiring one of these names would uninstall
  # a cluster component, which is `services.k3s.disable`'s job, not this one.
  packagedAddons = ["ccm" "coredns" "local-storage" "metrics-server" "rolebindings" "runtimes" "servicelb" "traefik"];
  # k3s names an AddOn after its file's text up to the first dot.
  dnsLabel = name: builtins.match "[a-z0-9]([-a-z0-9]*[a-z0-9])?" name != null && builtins.stringLength name <= 63;

  # Every object carries its app's name, so a retired app's leftovers can be
  # listed before k3s deletes them.
  appLabel = "homelab.k3s/app";
  labelsOf = name: {
    "app.kubernetes.io/managed-by" = "infra-nixCfg";
    ${appLabel} = name;
  };

  env = inputs.nixidy.lib.mkEnv {
    inherit pkgs;
    modules = [
      {
        # Required by nixidy's Argo CD outputs, which nothing here builds.
        nixidy.target = {
          repository = "k3s-auto-deploy";
          branch = "none";
        };
        nixidy.k8sVersion = cfg.kubernetesVersion;
        applications =
          lib.mapAttrs (_: app: {
            imports = [app.module];
            inherit (app) namespace;
            # The Namespace comes from objectsOf below, without Argo CD's
            # sync annotation that nixidy would add.
            createNamespace = false;
          })
          apps;
      }
    ];
  };

  objectsOf = name: app:
    map (lib.recursiveUpdate {metadata.labels = labelsOf name;}) (
      lib.optional app.createNamespace {
        apiVersion = "v1";
        kind = "Namespace";
        metadata.name = app.namespace;
      }
      ++ env.config.applications.${name}.objects
    );

  retiredManifest = pkgs.writeText "k3s-retired-addon.yaml" ''
    # Retired in homelab.k3s.retired. k3s deletes this AddOn's resources
    # because its name is also passed to --disable.
  '';

  kubeconfig = "/etc/rancher/k3s/k3s.yaml";
  kubectl = "${config.services.k3s.package}/bin/k3s kubectl --kubeconfig ${kubeconfig}";
  preview = pkgs.writeShellScript "k3s-apps-preview" ''
    set -u
    if [ ! -r ${kubeconfig} ]; then
      echo "k3s apps: no kubeconfig at ${kubeconfig}; skipping the cluster diff"
      exit 0
    fi
    ${lib.concatMapStrings (name: ''
        echo "k3s apps: ${name}"
        # Server-side dry run: fields this manifest sets and the cluster
        # would change. Fields only removed from the manifest are pruned by
        # the deploy controller but don't show here.
        ${kubectl} diff --server-side --force-conflicts --field-manager=infra-nixcfg-preview \
          -f ${config.services.k3s.manifests.${name}.source} || true
      '')
      (lib.attrNames apps)}
    ${lib.concatMapStrings (name: ''
        if ${kubectl} -n kube-system get addon ${name} >/dev/null 2>&1; then
          echo "k3s apps: ${name} is retired; k3s will delete everything this AddOn created, including:"
          ${kubectl} get all,pvc,configmap,secret,namespace -A -l ${lib.escapeShellArg "${appLabel}=${name}"} \
            -o name 2>/dev/null | sed 's/^/  /' || true
        fi
      '')
      cfg.retired}
  '';
in {
  options.homelab.k3s = {
    apps = mkOption {
      default = {};
      description = "k3s workloads as nixidy applications, one k3s AddOn each.";
      type = types.attrsOf (types.submodule ({name, ...}: {
        options = {
          enable = mkOption {
            type = types.bool;
            default = true;
            description = "Whether to render this app. Disabling it leaves its resources running; use `retired` to remove them.";
          };
          namespace = mkOption {
            type = types.str;
            default = name;
            description = "Namespace for the app's namespaced resources.";
          };
          createNamespace = mkOption {
            type = types.bool;
            default = true;
            description = "Whether the app's manifest includes its Namespace.";
          };
          module = mkOption {
            type = types.deferredModule;
            default = {};
            description = "nixidy application module: `resources`, `helm.releases`, `yamls`, ...";
          };
          images = mkOption {
            type = types.listOf types.package;
            default = [];
            description = "Nix-built OCI image tarballs to preload into containerd; use `imagePullPolicy = \"Never\"` for them.";
          };
        };
      }));
    };

    retired = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Former app names whose AddOns k3s should delete, with every resource they created.";
    };

    kubernetesVersion = mkOption {
      type = types.str;
      default = lib.versions.majorMinor config.services.k3s.package.version;
      defaultText = lib.literalExpression "lib.versions.majorMinor config.services.k3s.package.version";
      description = "Kubernetes API version (major.minor) that nixidy type-checks resources against.";
    };

    preview = mkOption {
      type = types.bool;
      default = true;
      description = "Print a server-side diff of every app during dry activation.";
    };
  };

  config = lib.mkIf (cfg.apps != {} || cfg.retired != []) {
    assertions =
      [
        {
          assertion = config.services.k3s.role == "server";
          message = "homelab.k3s: apps are auto-deployed manifests, which only a k3s server applies.";
        }
        {
          assertion = lib.all dnsLabel (lib.attrNames cfg.apps ++ cfg.retired);
          message = "homelab.k3s: app and retired names must be DNS labels (k3s names an AddOn after its file up to the first dot).";
        }
        {
          assertion = lib.intersectLists (lib.attrNames cfg.apps) cfg.retired == [];
          message = "homelab.k3s: ${toString (lib.intersectLists (lib.attrNames cfg.apps) cfg.retired)} is both an app and retired.";
        }
        {
          assertion = lib.intersectLists packagedAddons cfg.retired == [];
          message = "homelab.k3s: retired names must not be k3s's packaged components; use services.k3s.disable for those.";
        }
      ]
      ++ lib.concatLists (lib.mapAttrsToList (
          name: _:
            map (a: a // {message = "homelab.k3s.apps.${name}: ${a.message}";})
            env.config.applications.${name}.assertions
        )
        apps);

    services.k3s = {
      manifests =
        lib.mapAttrs (name: app: {content = objectsOf name app;}) apps
        // lib.genAttrs cfg.retired (_: {source = retiredManifest;});
      disable = cfg.retired;
      images = lib.concatMap (app: app.images) (lib.attrValues apps);
    };

    # k3s imports preloaded images when it starts, and the tarball's file name
    # stays the same across versions, so restart it whenever an image changes.
    # Running pods survive a k3s restart.
    systemd.services.k3s.restartTriggers = lib.concatMap (app: app.images) (lib.attrValues apps);

    system.activationScripts.k3s-apps-preview = lib.mkIf cfg.preview {
      supportsDryActivation = true;
      text = ''
        if [ "''${NIXOS_ACTION-}" = dry-activate ]; then
          ${preview}
        fi
      '';
    };
  };
}
