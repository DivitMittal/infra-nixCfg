# homelab.k3s (modules/hosts/nixos/k3s-apps.nix) against a minimal NixOS
# server: rendering, labels, retirement and the name guards. Never touches the
# private secrets input; each case is a few seconds of evaluation.
{
  lib,
  inputs,
}: let
  evaluateAs = role: k3s:
    (inputs.nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = {inherit inputs;};
      modules = [
        ../modules/hosts/nixos/k3s-apps.nix
        {
          services.k3s =
            {
              enable = true;
              inherit role;
            }
            // lib.optionalAttrs (role == "agent") {
              serverAddr = "https://server.example:6443";
              token = "example";
            };
          homelab.k3s = k3s;
          boot.loader.grub.enable = false;
          fileSystems."/" = {
            device = "none";
            fsType = "tmpfs";
          };
          system.stateVersion = "26.05";
        }
      ];
    }).config;
  evaluate = evaluateAs "server";
  passes = c: lib.all (a: a.assertion) c.assertions;

  web = {
    namespace = "web-ns";
    module.resources = {
      deployments.web.spec = {
        selector.matchLabels.app = "web";
        template = {
          metadata.labels.app = "web";
          spec.containers.web = {
            image = "registry.example/web:1";
            ports.http.containerPort = 8080;
          };
        };
      };
      services.web.spec = {
        selector.app = "web";
        ports.http.port = 80;
      };
    };
  };

  one = evaluate {apps.web = web;};
  objects = one.services.k3s.manifests.web.content;
  byKind = kind: lib.findFirst (o: o.kind == kind) null objects;

  retiring = evaluate {
    apps.web = web;
    retired = ["old-app"];
  };

  checks = {
    rendered = passes one && lib.sort lib.lessThan (map (o: o.kind) objects) == ["Deployment" "Namespace" "Service"];
    namespaceFirst = (lib.head objects).kind == "Namespace" && (lib.head objects).metadata.name == "web-ns";
    namespaced = (byKind "Deployment").metadata.namespace == "web-ns";
    typedPorts =
      (lib.head (byKind "Deployment").spec.template.spec.containers).ports
      == [
        {
          name = "http";
          containerPort = 8080;
        }
      ];
    labelled = lib.all (o: o.metadata.labels."homelab.k3s/app" == "web" && o.metadata.labels."app.kubernetes.io/managed-by" == "infra-nixCfg") objects;
    noArgoAnnotation = !((byKind "Namespace").metadata ? annotations);
    noNamespace = lib.all (o: o.kind != "Namespace") (evaluate {apps.web = web // {createNamespace = false;};}).services.k3s.manifests.web.content;
    disabledAppNotRendered = !((evaluate {apps.web = web // {enable = false;};}).services.k3s.manifests ? web);
    retiredDisabled = passes retiring && retiring.services.k3s.disable == ["old-app"];
    retiredKeepsEmptyManifest = lib.hasInfix "k3s-retired-addon" (toString retiring.services.k3s.manifests.old-app.source);
    retiredPreviewed = lib.hasInfix "dry-activate" retiring.system.activationScripts.k3s-apps-preview.text;
    imagesPreloaded = let
      image = inputs.nixpkgs.legacyPackages.x86_64-linux.hello;
      c = evaluate {apps.web = web // {images = [image];};};
    in
      c.services.k3s.images == [image] && lib.elem image c.systemd.services.k3s.restartTriggers;
    appAndRetiredRejected =
      !passes (evaluate {
        apps.web = web;
        retired = ["web"];
      });
    packagedRetireRejected = !passes (evaluate {retired = ["coredns"];});
    dottedNameRejected = !passes (evaluate {apps."web.v2" = web;});
    agentOnlyFailsOnApps = passes (evaluateAs "agent" {}) && !passes (evaluateAs "agent" {apps.web = web;});
  };
in
  ## One nix-unit test per check, so each failure is reported by name.
  lib.mapAttrs' (name: value:
    lib.nameValuePair "test${lib.toUpper (lib.substring 0 1 name)}${lib.substring 1 (-1) name}" {
      expr = value;
      expected = true;
    })
  checks
