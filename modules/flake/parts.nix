{ inputs, ... }:

# flake-parts setup. `flake.modules.<class>.<aspect>` holds the lower-level
# modules: nixos.{base,desktop,<host>} and homeManager.{base,desktop,<host>}.
{
  imports = [ inputs.flake-parts.flakeModules.modules ];
  systems = [ "x86_64-linux" ];
}
