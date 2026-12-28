# System-wide theming via Stylix (catppuccin-mocha, dark), plus the per-app
# opt-outs on the home side for apps themed by noctalia or their own config.
# Anything noctalia's theme templates write must opt out here, or HM activation
# fails on the clobbered file at the next-but-one rebuild.
{
  flake.modules.nixos.desktop = { pkgs, ... }: {
    stylix = {
      enable = true;
      autoEnable = true;
      polarity = "dark";
      base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-mocha.yaml";
    };
  };

  flake.modules.homeManager.desktop = {
    stylix.targets.kitty.enable = false;
    stylix.targets.noctalia.enable = false;
    # noctalia's yazi theme template rewrites ~/.config/yazi/theme.toml at
    # runtime; when stylix also manages that file, home-manager activation
    # trips over the runtime copy / stale .backup on every later rebuild.
    stylix.targets.yazi.enable = false;
    # rofi isn't used, and stylix's rofi target sets the renamed
    # programs.rofi.font, which warns on every eval.
    stylix.targets.rofi.enable = false;
  };
}
