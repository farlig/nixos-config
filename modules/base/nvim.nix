{ inputs, ... }:

# Neovim with LazyVim (lazyvim-nix), the default editor on every host.
{
  flake.modules.homeManager.base = {
    imports = [ inputs.lazyvim.homeManagerModules.default ];

    programs.neovim = {
      enable = true;
      viAlias = true;
      vimAlias = true;
      defaultEditor = true;
    };
    programs.lazyvim.enable = true;
  };
}
