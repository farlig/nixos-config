# Shared boot behaviour: EFI variable access. The bootloader itself (limine vs
# systemd-boot) and the kernel package are machine-specific and stay in the
# host module; the quiet/splash/plymouth boot is desktop-only and lives in
# modules/desktop (the headless server wants its console messages visible).
{
  flake.modules.nixos.base = {
    boot.loader.efi.canTouchEfiVariables = true;
  };
}
