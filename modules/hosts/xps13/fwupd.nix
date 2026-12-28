{
  flake.modules.nixos.xps13 = {
    # Firmware updates via LVFS (Dell has good LVFS coverage).
    services.fwupd.enable = true;
  };
}
