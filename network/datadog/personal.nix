# Datadog account objects. The Agent on each host is Nix, not this stack.
# API keys stay in age files and are supplied as DD_API_KEY and DD_APP_KEY.
_: {
  terraform = {
    required_version = ">= 1.10.0";
    required_providers.datadog = {
      source = "DataDog/datadog";
      version = "= 4.33.0";
    };
    encryption = {
      key_provider.pbkdf2.state.passphrase = "\${var.state_passphrase}";
      method.aes_gcm.state.keys = "\${key_provider.pbkdf2.state}";
      state = {
        method = "method.aes_gcm.state";
        enforced = true;
      };
      plan = {
        method = "method.aes_gcm.state";
        enforced = true;
      };
    };
  };

  variable = {
    state_passphrase = {
      type = "string";
      sensitive = true;
      description = "Persistent passphrase for encrypted state and plans. Decrypt homelab/datadog-tofu-passphrase.age.";
      validation = {
        condition = "\${length(var.state_passphrase) >= 32}";
        error_message = "Retain a state encryption passphrase of at least 32 characters.";
      };
    };
    datadog_site = {
      type = "string";
      default = "datadoghq.com";
      description = "Grant site. datadoghq.com, datadoghq.eu, us3.datadoghq.com, or us5.datadoghq.com.";
      validation = {
        condition = "\${can(regex(\"datadoghq\", var.datadog_site))}";
        error_message = "Set TF_VAR_datadog_site to the grant's Datadog site.";
      };
    };
  };

  locals.api_url = "https://api.\${var.datadog_site}";

  provider.datadog = {
    api_url = "\${local.api_url}";
  };

  resource.datadog_synthetics_test.qezta = {
    name = "qezta.com";
    type = "api";
    subtype = "http";
    status = "live";
    locations = ["aws:ap-south-1" "aws:eu-central-1"];
    tags = ["env:homelab"];
    message = "qezta.com failed from outside the LAN.";
    request_definition = {
      method = "GET";
      url = "https://qezta.com";
    };
    assertion = [
      {
        type = "statusCode";
        operator = "is";
        target = "200";
      }
    ];
    options_list = {
      tick_every = 900;
    };
  };

  resource.datadog_synthetics_test.divit = {
    name = "divit.qezta.com";
    type = "api";
    subtype = "http";
    status = "live";
    locations = ["aws:ap-south-1" "aws:eu-central-1"];
    tags = ["env:homelab"];
    message = "divit.qezta.com failed from outside the LAN.";
    request_definition = {
      method = "GET";
      url = "https://divit.qezta.com";
    };
    assertion = [
      {
        type = "statusCode";
        operator = "is";
        target = "200";
      }
    ];
    options_list = {
      tick_every = 900;
    };
  };

  resource.datadog_monitor.agent = {
    name = "Homelab Datadog Agent is not reporting";
    type = "service check";
    query = ''"datadog.agent.up".over("env:homelab").by("host").last(2).count_by_status()'';
    message = "An env:homelab Agent stopped reporting. Hosts: VPS0, VPS1, VPS2, T2, T3.";
    tags = ["env:homelab"];
    notify_no_data = true;
    no_data_timeframe = 30;
    monitor_thresholds = {
      warning = 1;
      critical = 1;
    };
  };

  resource.datadog_monitor.disk = {
    name = "Homelab disk is nearly full";
    type = "metric alert";
    query = "avg(last_10m):max:system.disk.in_use{env:homelab,!device:tmpfs} by {host,device} > 0.9";
    message = "A homelab disk is past 90% full.";
    tags = ["env:homelab"];
    monitor_thresholds = {
      critical = 0.9;
    };
  };

  resource.datadog_monitor.memory = {
    name = "Homelab memory is nearly full";
    type = "metric alert";
    query = "avg(last_10m):avg:system.mem.pct_usable{env:homelab} by {host} < 0.1";
    message = "A homelab host has under 10% usable memory.";
    tags = ["env:homelab"];
    monitor_thresholds = {
      critical = 0.1;
    };
  };
}
