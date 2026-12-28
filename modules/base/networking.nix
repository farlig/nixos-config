# Connectivity common to all hosts. The hostname itself is set in each host's
# modules/hosts/<name>/host.nix. Bluetooth is per-host (both desktops enable it,
# the headless server does not) and upower is xps13-only.
{
  flake.modules.nixos.base = {
    networking.networkmanager.enable = true;

    services.tailscale.enable = true;
  };
}
