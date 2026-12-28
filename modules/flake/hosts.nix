{ inputs, config, ... }:

# The machines. Each is a NixOS system built from a few aspects: nixos.base on
# every host, nixos.desktop on top of it on the desktop/laptop, and the
# host's own aspect, assembled from the files in modules/hosts/<name>.
let
  inherit (config.flake.modules) nixos;
  mkHost = modules: inputs.nixpkgs.lib.nixosSystem { inherit modules; };
in
{
  flake.nixosConfigurations = {
    xps13 = mkHost [ nixos.base nixos.desktop nixos.xps13 ];
    antonixos = mkHost [ nixos.base nixos.desktop nixos.antonixos ];
    bank = mkHost [ nixos.base nixos.bank ];
  };
}
