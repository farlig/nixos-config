{ config, ... }:

# bank — the home server. Headless: built from nixos.base (NOT nixos.desktop)
# plus the server features in this directory (ZFS, Docker, NFS, snapshots, …).
# docs/truenas-migration.md holds the install runbook for rebuilding the box
# from scratch.
let
  inherit (config.flake.modules) homeManager;
in
{
  flake.modules.nixos.bank = {
    imports = [ ./_hardware-configuration.nix ];

    networking.hostName = "bank";
    # Required by ZFS to detect pool ownership; unique per machine, keep stable.
    networking.hostId = "9d67a92d";

    # Bootloader: systemd-boot on the NVMe. Root is plain ext4 there; ZFS is used
    # only for the data pool.
    boot.loader.systemd-boot.enable = true;
    boot.loader.systemd-boot.configurationLimit = 10;

    # Stock kernel — ZFS needs a kernel it has a matching module for, so NOT the
    # CachyOS kernel used on antonixos. The nixpkgs default tracks a ZFS-supported
    # series; leave it unset unless a rebuild complains, then pin an LTS here.

    # Cap the systemd journal at 5G (it defaults to ≤10% of the fs, ~90G here).
    services.journald.settings.Journal.SystemMaxUse = "5G";

    # Lean home-manager profile on top of homeManager.base: the headless zsh.
    home-manager.users.anton.imports = [ homeManager.bank ];
  };
}
