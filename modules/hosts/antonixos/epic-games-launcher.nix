# Epic Games Launcher (package in _epic-games-launcher.pkg.nix). Its download
# is kept in the store so a GC doesn't force a re-fetch.
{
  flake.modules.nixos.antonixos = { pkgs, ... }:
    let
      epic-games-launcher = pkgs.callPackage ./_epic-games-launcher.pkg.nix { };
    in
    {
      environment.systemPackages = [ epic-games-launcher ];
      system.extraDependencies = [ epic-games-launcher.src ];
    };
}
