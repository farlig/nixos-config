{ config, ... }:

# xps13 — the schoolwork laptop. nixos.desktop plus the files in this
# directory: LUKS2 (in _hardware-configuration.nix), power management,
# fingerprint, firmware updates, Bitwarden as a Flatpak.
let
  inherit (config.flake.modules) homeManager;
in
{
  flake.modules.nixos.xps13 = { pkgs, ... }: {
    imports = [ ./_hardware-configuration.nix ];

    networking.hostName = "xps13";

    # Bootloader: systemd-boot, no menu delay.
    boot.loader.systemd-boot.enable = true;
    # Cap boot-menu generations so the ESP can't fill up.
    boot.loader.systemd-boot.configurationLimit = 10;
    boot.loader.timeout = 0;

    # Resume from the encrypted swap volume (hibernation support; lid-close
    # stays poweroff — hibernation is possible, not the default).
    boot.resumeDevice = "/dev/mapper/cryptswap";

    # Latest mainline kernel.
    boot.kernelPackages = pkgs.linuxPackages_latest;

    # Wireless is managed by NetworkManager (enabled in modules/base/networking.nix).
    # NM's default wpa_supplicant backend already turns on networking.wireless.enable
    # itself (integrated D-Bus mode), so no explicit wpa_supplicant config is needed
    # here. Only set networking.wireless.* if switching to a standalone, hand-declared
    # wpa_supplicant setup instead of NM (see NixOS wiki: Wpa_supplicant).

    # Keyboard layout for this machine (console keymap is shared in
    # modules/base/locale.nix). Keep in agreement with config-xps13.kdl.
    services.xserver.xkb = {
      layout = "dk";
      variant = "";
    };

    # Laptop peripherals/battery. upower is wanted only here — the desktop and
    # server go without (bluetooth is also enabled on antonixos).
    hardware.bluetooth.enable = true;
    services.upower.enable = true;

    home-manager.users.anton.imports = [ homeManager.xps13 ];
  };
}
