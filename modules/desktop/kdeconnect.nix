# Phone integration (clipboard/files/notifications) over the LAN — no
# bluetooth involved. Opens TCP+UDP 1714-1764 in the firewall. The tray
# indicator is spawned from each host's niri config.
{
  flake.modules.nixos.desktop = {
    programs.kdeconnect.enable = true;
  };
}
