{
  flake.modules.homeManager.desktop = { config, pkgs, ... }: {
    programs.kitty = {
        enable = true;
        font = {
            name = "JetBrainsMono Nerd Font";
            size = 10;
          };
      };
  };
}
