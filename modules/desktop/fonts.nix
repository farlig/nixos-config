{
  flake.modules.nixos.desktop = { pkgs, lib, ... }: {
    fonts.enableDefaultPackages = lib.mkDefault true;
    fonts.packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      # Fallbacks so emoji and CJK render instead of tofu boxes.
      noto-fonts
      noto-fonts-color-emoji
      noto-fonts-cjk-sans
      # Microsoft fonts (Arial, Times New Roman, Calibri, Cambria, …) so Office
      # documents keep their layout instead of reflowing onto substitutes.
      corefonts
      vista-fonts
    ];
  };
}
