# Twintail Launcher — a multi-platform launcher for anime-styled games (mod
# support, downloads, QoL for Genshin/Star Rail/etc). Not packaged in nixpkgs,
# so it comes from Flathub via nix-flatpak. antonixos (gaming desktop) only; Flatpak
# itself and the nix-flatpak HM module come from modules/desktop/flatpak.nix.
# nix-flatpak wires up the flathub remote itself, so just naming the app is enough.
{
  flake.modules.homeManager.antonixos = {
    services.flatpak.packages = [ "app.twintaillauncher.ttl" ];
  };
}
