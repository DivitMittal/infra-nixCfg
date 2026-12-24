# sing-box config shared by L1 and M1, built from ./split.nix. Returned as fragments
# by file name, because sing-box merges the files it is given: objects by key, lists
# appended in file-name order. A provider's WireGuard endpoint is not here, since it
# holds the key (./wireguard.py writes it on the device).
{
  lib,
  platform, # "android" or "darwin", a column of split.nix
  split ? import ./split.nix,
}: let
  providers = ["mullvad" "proton" "warp"];
  exits = ["direct"] ++ providers;
  inherit (lib) concatMap filter optionalAttrs;

  sites = concatMap (exit: split.${exit}.sites) exits;
  apps = concatMap (exit: split.${exit}.${platform}) exits;
  nested = filter (site: lib.any (other: other != site && lib.hasSuffix ".${other}" site) sites) sites;

  match =
    {
      android = names: {package_name = names;};
      # Helpers run from inside the bundle: Helium.app/Contents/Frameworks/...
      darwin = names: {process_path_regex = map (name: "/${lib.escapeRegex name}[.]app/") names;};
    }
    .${
      platform
    };

  # DNS over TLS to 1.1.1.1, through a tunnel unless the exit is direct.
  resolver = exit:
    {
      type = "tls";
      tag = "dns-${exit}";
      server = "1.1.1.1";
    }
    // optionalAttrs (exit != "direct") {detour = exit;};

  # Rule order is site, then app, then `route.final`.
  siteRules = exit: let
    domain_suffix = split.${exit}.sites;
  in
    optionalAttrs (domain_suffix != []) {
      "route-1-sites-${exit}" = {
        dns.rules = [
          # No HTTPS record, so no Encrypted ClientHello to hide the name we route by.
          {
            inherit domain_suffix;
            query_type = ["HTTPS" "SVCB"];
            action = "predefined";
          }
          # Ask through the same exit, or a CDN answers for the wrong country.
          {
            inherit domain_suffix;
            server = "dns-${exit}";
          }
        ];
        route.rules = [
          {
            inherit domain_suffix;
            outbound = exit;
          }
        ];
      };
    };
  appRules = exit:
    optionalAttrs (split.${exit}.${platform} != []) {
      "route-2-apps-${exit}".route.rules = [(match split.${exit}.${platform} // {outbound = exit;})];
    };
in
  assert lib.attrNames split == lib.sort lib.lessThan exits;
  assert lib.assertMsg (lib.allUnique sites && lib.allUnique apps) "split.nix: a site or app is listed twice";
  assert lib.assertMsg (nested == []) "split.nix: ${toString nested} is already covered by its parent domain";
  assert lib.assertMsg (lib.all (site: builtins.match "[a-z0-9-]+([.][a-z0-9-]+)+" site != null) sites) "split.nix: sites are plain lowercase domains"; {
    inherit providers split;
    # Providers that something is pinned to, and those that an app is pinned to.
    routed = filter (p: split.${p}.sites != [] || split.${p}.${platform} != []) providers;
    pinned = filter (p: split.${p}.${platform} != []) providers;

    # Stay on the LAN's and the tailnet's own routes.
    local4 = ["10.0.0.0/8" "100.64.0.0/10" "169.254.0.0/16" "172.16.0.0/12" "192.168.0.0/16" "224.0.0.0/3"];
    local6 = ["fc00::/7" "fe80::/10" "ff00::/8"];

    # From the benchmarking blocks, which nothing else uses. It must stay clear of the
    # ranges above: sing-box answers the TUN's TCP connections from this address, and
    # an excluded one has no route back.
    tunAddress = ["198.18.0.1/30" "2001:2::1/126"];

    # `base` always loads. `home` is how to reach the home router's DNS server.
    base = home: {
      log.level = "warn";
      dns =
        {
          servers = [
            # Only looks up a provider's endpoint when its profile names a host.
            {
              type = "udp";
              tag = "bootstrap";
              server = "1.1.1.1";
            }
            (resolver "direct")
            ({
                type = "udp";
                tag = "home";
                server = "192.168.2.1";
              }
              // home)
          ];
          rules = [
            {
              domain_suffix = ["lan" "lab.qezta.com"];
              server = "home";
            }
          ];
        }
        // optionalAttrs (sites != []) {reverse_mapping = true;};
      outbounds = [
        {
          type = "direct";
          tag = "direct";
        }
      ];
      route = {
        auto_detect_interface = true;
        default_domain_resolver = "bootstrap";
        rules =
          [
            {
              port = 53;
              action = "hijack-dns";
            }
          ]
          # Read the site's name from TLS, QUIC or HTTP. Other ports go by the name
          # last looked up for the address.
          ++ lib.optional (sites != []) {
            port = [80 443];
            action = "sniff";
          };
      };
    };

    # `provider-P` loads with P's endpoint, `mode-P` when P carries everything else.
    fragments = lib.mergeAttrsList (map siteRules exits
      ++ map appRules (filter (exit: exit != "direct" || platform != "android") exits)
      ++ map (p: {
        "provider-${p}".dns.servers = [(resolver p)];
        "mode-${p}" = {
          dns.final = "dns-${p}";
          route.final = p;
        };
      })
      providers);
  }
