{ inputs, config, ... }:

# home-manager as a NixOS module, for anton on every host. Every host gets
# homeManager.base; modules/desktop adds homeManager.desktop and each host
# module adds homeManager.<host>.
let
  inherit (config.flake.modules) homeManager;
in
{
  flake.modules.nixos.base = {
    imports = [ inputs.home-manager.nixosModules.home-manager ];

    home-manager = {
      useUserPackages = true;
      useGlobalPkgs = true;
      backupFileExtension = "backup";
      users.anton.imports = [ homeManager.base ];
    };
  };

  flake.modules.homeManager.base = {
    home.username = "anton";
    home.homeDirectory = "/home/anton";
  };
}
