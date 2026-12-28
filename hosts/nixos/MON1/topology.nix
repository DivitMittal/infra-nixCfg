_: {
  topology.self = {
    hardware.info = "Lenovo S100 (Intel Atom, 2 GiB RAM) - monitoring node: status page :80 and on the panel, Prometheus :9090, Grafana :3000, blackbox probes. Formerly the bare-metal OpenWrt router R1 (that name now belongs to the router VM on T1)";
    interfaces.lan0 = {
      network = "home";
      type = "ethernet";
    };
    services = {
      status = {
        name = "Status page";
        info = "http://mon1.lab.qezta.com";
      };
      prometheus = {
        name = "Prometheus";
        info = "http://MON1:9090";
      };
      grafana = {
        name = "Grafana";
        info = "http://MON1:3000";
      };
    };
  };
}
