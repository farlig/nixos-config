{ config, ... }:

# antonixos — the gaming desktop. nixos.desktop plus the files in this
# directory: Limine + secure boot, the CachyOS kernel, NVIDIA, gaming.
let
  inherit (config.flake.modules) homeManager;
in
{
  flake.modules.nixos.antonixos = { pkgs, ... }: {
    imports = [ ./_hardware-configuration.nix ];

    networking.hostName = "antonixos";

    # Bootloader: Limine with secure boot and a Windows entry.
    boot.loader.limine = {
      enable = true;
      secureBoot.enable = true;
      # Cap boot-menu generations so the ESP can't fill up.
      maxGenerations = 10;
      extraEntries = ''
        /Windows
          protocol: efi
          path: uuid(98ecdeb2-5ef3-42e4-93f8-57693c8a2894):/EFI/Microsoft/Boot/bootmgfw.efi
      '';
    };
    boot.loader.timeout = 3;

    # CachyOS kernel.
    boot.kernelPackages = pkgs.linuxPackages_cachyos;

    # Keyboard layout for this machine (console keymap is shared in
    # modules/base/locale.nix). Keep in agreement with config-antonixos.kdl.
    services.xserver.xkb = {
      layout = "eu";
      variant = "";
    };

    # Bluetooth (controllers, headphones). upower stays laptop-only.
    hardware.bluetooth.enable = true;

    # NVIDIA (CachyOS build).
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };
    services.xserver.videoDrivers = [ "nvidia" ];
    hardware.nvidia = {
      modesetting.enable = true;
      powerManagement.enable = false;
      powerManagement.finegrained = false;
      open = true;
      nvidiaSettings = true;
      nvidiaPersistenced = true;
      package = pkgs.nvidia_cachyos;
    };

    home-manager.users.anton.imports = [ homeManager.antonixos ];
  };
}
