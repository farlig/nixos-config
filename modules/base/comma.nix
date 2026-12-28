{ inputs, ... }:

# comma (`,`) — run a program without installing it: `, cowsay hi` fetches
# cowsay for that one invocation. Backed by the nix-index-database flake's
# prebuilt, weekly-updated database (nixos-unstable), so it works out of the
# box with no local `nix-index` run.
{
  flake.modules.homeManager.base = {
    imports = [ inputs.nix-index-database.homeModules.nix-index ];

    programs.nix-index-database.comma.enable = true;
  };
}
