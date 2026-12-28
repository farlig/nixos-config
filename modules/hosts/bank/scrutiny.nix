# Storage status web UI
# Scrutiny — SMART/disk-health dashboard with history — runs as a Docker
# compose stack, not through this module: the stack uses the Staros-Labs fork,
# which adds the ZFS pool monitoring the nixpkgs module's image lacks. The
# container publishes the web UI on host port 8083, the port Caddy and the
# firewall rule below expect. The module block below stays as a fallback: its
# InfluxDB data lives at /var/lib/influxdb2 (a StateDirectory NixOS never
# garbage-collects), so enabling it brings the dashboard back with its history.
# services.scrutiny = {
#   enable = true;
#   influxdb.enable = true;          # bundled InfluxDB2 backend on localhost:8086
#   collector.enable = true;         # runs smartctl periodically, POSTs to the web app
#   collector.schedule = "*-*-* *:00:00"; # hourly (default is once daily at midnight)
#   settings.web.listen.port = 8083; # 8080 is in use on bank
# };
{
  flake.modules.nixos.bank = {
    # Reachable over Tailscale (bank:8083) and to the Caddy container. The port is
    # served by the scrutiny Docker container.
    networking.firewall.allowedTCPPorts = [ 8083 ];
  };
}
