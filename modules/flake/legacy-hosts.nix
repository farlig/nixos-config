{ inputs, ... }:
let
  mkHost = hostName: inputs.nixpkgs.lib.nixosSystem {
    specialArgs = { inherit inputs hostName; };
    modules = [ ../../legacy/hosts/${hostName} ];
  };
in
{
  flake.nixosConfigurations = {
    xps13 = mkHost "xps13";
  };
}
