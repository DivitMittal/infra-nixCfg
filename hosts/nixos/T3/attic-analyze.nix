# Keeps SQLite's planner statistics in attic's database. attic never runs
# ANALYZE, and without statistics SQLite looks up each uploaded chunk through
# the index on (state, holders_count), which matches nearly every row, instead
# of the one on chunk_hash. That took 0.2-0.4 s per chunk on attic's only
# connection, so requests failed with "Connection pool timed out".
#
# Runs at boot and daily, so an index added by an attic update gets statistics
# too. attic keeps running: its open connection picks them up by itself.
{
  config,
  lib,
  pkgs,
  ...
}: {
  systemd.services.attic-analyze = {
    description = "Update the planner statistics of attic's database";
    wantedBy = ["multi-user.target"];
    # attic-darwin-cache waits until atticd answers, so migrations are done.
    after = ["atticd.service" "attic-darwin-cache.service"];
    startAt = "daily";
    path = [pkgs.sqlite];
    # Same dynamic user, state directory and sandbox as atticd.
    serviceConfig =
      lib.attrsets.removeAttrs config.systemd.services.atticd.serviceConfig [
        "EnvironmentFile"
        "ExecStart"
        "Restart"
        "RestartSec"
      ]
      // {
        Type = "oneshot";
        PrivateNetwork = true;
      };
    # The limit keeps the write lock to a fraction of a second.
    script = ''
      db=/var/lib/atticd/server.db
      if [ ! -e "$db" ]; then
        echo "no database yet"
        exit 0
      fi
      sqlite3 -bail "$db" <<'SQL'
      .timeout 60000
      PRAGMA analysis_limit = 1000;
      ANALYZE;
      SQL
    '';
  };
}
