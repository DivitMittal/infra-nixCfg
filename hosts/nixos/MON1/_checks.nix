# What MON1 watches: the one list its Prometheus targets (monitoring.nix), alerts
# and status page (status.nix) are generated from. `name` is what people read and is unique across the lists;
# `address` is the Prometheus `instance`.
#
# T1's host address is static (hosts/nixos/T1/router-vm.nix). The others take
# DHCP leases from the router, whose dnsmasq answers for `<host>.lan`.
{
  # node_exporter
  node = [
    {
      name = "T1";
      address = "192.168.2.3:9100";
    }
    {
      name = "T2";
      address = "T2.lan:9100";
    }
    {
      name = "T3";
      address = "T3.lan:9100";
    }
    {
      name = "MON1";
      address = "localhost:9100";
    }
  ];

  # blackbox, ICMP
  ping = [
    {
      name = "router";
      address = "192.168.2.1";
    }
    {
      name = "S1";
      address = "192.168.2.2";
    }
    # Internet, via whichever PPPoE line mwan3 picks.
    {
      name = "internet (Cloudflare)";
      address = "1.1.1.1";
    }
    {
      name = "internet (Google)";
      address = "8.8.8.8";
    }
  ];

  # blackbox, HTTP 2xx
  http = [
    {
      name = "router web UI";
      address = "http://192.168.2.1";
    }
    {
      name = "S1 web UI";
      address = "http://192.168.2.2";
    }
    {
      name = "Home Assistant";
      address = "http://192.168.2.3:8123";
    }
    {
      name = "RSSHub";
      address = "http://T3.lan:31200";
    }
    {
      name = "qezta.com";
      address = "https://www.qezta.com";
    }
    {
      name = "divit.qezta.com";
      address = "https://divit.qezta.com";
    }
  ];
}
