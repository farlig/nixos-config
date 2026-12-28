{ inputs, config, ... }:

# nixos.desktop — the graphical desktop/laptop profile, layered on nixos.base
# by the desktop hosts (modules/flake/hosts.nix). Every file in modules/desktop
# adds to it (and to homeManager.desktop); the headless server never imports it.
let
  inherit (config.flake.modules) homeManager;
in
{
  flake.modules.nixos.desktop = {
    imports = [
      # External flake modules the desktop features rely on.
      inputs.chaotic.nixosModules.default
      inputs.stylix.nixosModules.stylix
      inputs.noctalia-greeter.nixosModules.default
      inputs.luciole.nixosModules.default
    ];

    home-manager.users.anton.imports = [ homeManager.desktop ];
  };
}
