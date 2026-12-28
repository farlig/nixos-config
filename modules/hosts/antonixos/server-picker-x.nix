# Server Picker X (package in _server-picker-x.pkg.nix), with its iptables
# helper using the firewall's own iptables.
{
  flake.modules.nixos.antonixos = { config, pkgs, ... }: {
    environment.systemPackages = [
      (pkgs.callPackage ./_server-picker-x.pkg.nix {
        iptables = config.networking.firewall.package;
      })
    ];
  };
}
