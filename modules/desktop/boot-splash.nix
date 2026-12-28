# Quiet, graphical boot. Desktop-only: the headless server keeps a plain
# verbose console, so this does not belong in modules/base/boot.nix.
{
  flake.modules.nixos.desktop = {
    boot.consoleLogLevel = 3;
    boot.kernelParams = [
      "quiet"
      "splash"
      "loglevel=3"
      "systemd.show_status=auto"
      "rd.udev.log_level=3"
      "udev.log_priority=3"
      "vt.global_cursor_default=0"
    ];
    boot.plymouth.enable = true;
  };
}
