{
  flake.modules.nixos.xps13 = {
    # Laptop power management. Lid close suspends, then hibernates after 15 min
    # — the LUKS keys leave RAM at that point, so a bagged laptop ends up as
    # protected as if powered off, without losing the session on every lid close.
    # On AC the lid only locks (swayidle catches the logind lock signal; see
    # idle.nix for the idle chain).
    services.logind.settings.Login = {
      HandleLidSwitch = "suspend-then-hibernate";
      HandleLidSwitchExternalPower = "lock";
    };
    systemd.sleep.settings.Sleep.HibernateDelaySec = "15min";
    services.thermald.enable = true;
    services.auto-cpufreq.enable = true;
    services.auto-cpufreq.settings = {
      battery = {
        governor = "powersave";
        turbo = "never";
      };
      charger = {
        governor = "performance";
        turbo = "auto";
      };
    };
    powerManagement.powertop.enable = true;

    # Disable secretmem (memfd_secret) system-wide. Bitwarden Desktop (>= 2026.5.0,
    # via Electron/Chromium) parks its decrypted vault in memfd_secret memory,
    # whose pages are unmapped from the kernel direct map and so cannot be written
    # into a hibernation image — the kernel responds by disabling hibernation
    # entirely (`/sys/power/disk` reads [disabled]) for as long as any secretmem
    # user exists. With hibernation disabled, HandleLidSwitch=suspend-then-hibernate
    # degrades to a plain, battery-draining s2idle suspend (there is no S3 on this
    # firmware). Turning secretmem off makes memfd_secret fall back to ordinary
    # memory, so hibernation stays available.
    # Upstream bug: https://github.com/bitwarden/clients/issues/21661
    # Trade-off: those secrets now live in normal, swappable RAM; but a hibernation
    # image writes all of RAM to swap anyway, and cryptswap is LUKS-encrypted, so
    # they are protected at rest regardless. Verify with `cat /sys/power/disk`.
    boot.kernelParams = [ "secretmem.enable=0" ];
  };
}
