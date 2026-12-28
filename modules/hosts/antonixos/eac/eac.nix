# Easy Anti-Cheat Linux v2 boot: the `eac` specialisation runs NixOS on CachyOS's
# signed EAC kernel and signed nvidia-open modules (./_packages.nix).
#
# EAC only passes when that kernel is started by CachyOS's signed systemd-boot,
# which verifies and measures it into the TPM; Limine does neither. So the
# signed systemd-boot lives in EFI/cachyos-eac on the ESP with its own firmware
# entry ("CachyOS EAC"), and every bootloader install refreshes its single entry
# (loader/entries/cachyos-eac.conf) from the default generation's `eac`
# specialisation. The kernel and initrd are copied to
# <ESP>/<machine-id>/linux-cachyos-eac/, the layout CachyOS's eac-status checks.
# Limine stays the default; `eac-reboot` sets BootNext for a single EAC boot.
# The specialisation also gets a Limine menu entry, which boots but fails EAC.
#
# One-time setup, as root: `eac-setup` appends the CachyOS EAC CA to the
# Secure Boot db and creates the firmware entry. In the EAC boot, `sudo
# eac-status` checks every requirement.
{
  flake.modules.nixos.antonixos = { config, lib, pkgs, ... }:
  let
    eac = import ./_packages.nix { inherit lib pkgs; };
    esp = config.boot.loader.efi.efiSysMountPoint;
    ca = "${eac.signingKey}/cachyos-eac-ca.crt";
    label = "CachyOS EAC";
    loaderPath = ''\EFI\cachyos-eac\systemd-bootx64.efi'';

    # Shared by the scripts below: exactly one signature, made by the CachyOS EAC CA.
    signedByCachyos = ''
      signed_by_cachyos() {
        sbverify --cert ${ca} "$1" >/dev/null 2>&1 \
          && [ "$(sbverify --list "$1" 2>/dev/null | grep -c '^signature')" -eq 1 ]
      }
    '';

    # The firmware entry for the signed systemd-boot on this ESP, preferring an
    # active one.
    findEntry = ''
      eac_bootnum() {
        local partuuid entries num
        partuuid=$(lsblk -no PARTUUID "$(findmnt -no SOURCE ${esp})")
        entries=$(efibootmgr | grep -iF "$partuuid" | grep -iF '${loaderPath}' || true)
        num=$(sed -n 's/^Boot\([0-9A-F]\{4\}\)\* ${label}\t.*/\1/;T;p;q' <<< "$entries")
        [ -n "$num" ] || num=$(sed -n 's/^Boot\([0-9A-F]\{4\}\)  ${label}\t.*/\1/;T;p;q' <<< "$entries")
        [ -n "$num" ] && echo "$num"
      }
    '';

    tools = with pkgs; [
      coreutils gnugrep gnused diffutils util-linux efibootmgr sbctl sbsigntool openssl systemd
    ];

    # Run by the bootloader installer, after the system profile points at the new
    # default generation.
    bootEntry = pkgs.writeShellApplication {
      name = "eac-boot-entry";
      runtimeInputs = tools;
      text = ''
        ${signedByCachyos}
        update() {
          cmp -s "$1" "$2" && return 0
          install -Dm644 "$1" "$2.tmp"
          mv -f "$2.tmp" "$2"
        }

        # The default generation's specialisation. The argument isn't used: when
        # switching to a specialisation, the installer gets that specialisation's
        # toplevel instead of the generation's.
        spec=/nix/var/nix/profiles/system/specialisation/eac
        if [ ! -e "$spec" ]; then
          echo "eac: the default generation has no eac specialisation, EAC boot entry left as it is"
          exit 0
        fi
        spec=$(readlink -f "$spec")
        kernel=$(readlink -f "$spec/kernel")
        if ! signed_by_cachyos "$kernel"; then
          echo "eac: WARNING: $kernel is not signed by the CachyOS EAC CA alone, EAC boot entry not updated" >&2
          exit 0
        fi

        dir="/$(cat /etc/machine-id)/linux-cachyos-eac"
        update "$kernel" "${esp}$dir/vmlinuz"
        update "$spec/initrd" "${esp}$dir/initramfs"
        update ${eac.systemdBoot}/systemd-bootx64.efi "${esp}/EFI/cachyos-eac/systemd-bootx64.efi"

        tmp=$(mktemp)
        printf 'title   NixOS (EAC)\nlinux   %s\ninitrd  %s\noptions init=%s %s\n' \
          "$dir/vmlinuz" "$dir/initramfs" "$spec/init" "$(cat "$spec/kernel-params")" > "$tmp"
        update "$tmp" "${esp}/loader/entries/cachyos-eac.conf"
        # This systemd-boot only ever starts the EAC entry, so no menu.
        printf 'default cachyos-eac.conf\ntimeout 0\n' > "$tmp"
        update "$tmp" "${esp}/loader/loader.conf"
        rm -f "$tmp"
        echo "eac: EAC boot entry points at $spec"
      '';
    };

    # One-time: CA into db (sbctl appends it with the KEK, PK/KEK untouched) and
    # the firmware entry for the signed systemd-boot. Key backups land in
    # /var/lib/eac-setup.
    setup = pkgs.writeShellApplication {
      name = "eac-setup";
      runtimeInputs = tools;
      text = ''
        ${findEntry}
        die() { echo "eac-setup: $*" >&2; exit 1; }
        [ "$(id -u)" -eq 0 ] || die "run as root"

        [ "$(cat /sys/class/tpm/tpm0/tpm_version_major 2>/dev/null)" = 2 ] || die "no TPM 2.0"
        # The firmware's IOMMU table: IVRS on AMD, DMAR on Intel (numbered if several).
        iommu=0
        for t in /sys/firmware/acpi/tables/IVRS* /sys/firmware/acpi/tables/DMAR*; do
          [ -e "$t" ] && iommu=1
        done
        [ "$iommu" -eq 1 ] || die "IOMMU disabled in firmware"
        sbctl status | grep -q 'Secure Boot:.*Enabled' || die "Secure Boot is disabled"
        sbctl status | grep -q 'Setup Mode:.*Disabled' || die "firmware is in Setup Mode"
        [ -f /var/lib/sbctl/keys/KEK/KEK.key ] || die "no sbctl KEK to sign the db update with"
        [ -f ${esp}/EFI/cachyos-eac/systemd-bootx64.efi ] || die "signed systemd-boot not on the ESP yet, rebuild first"

        state=/var/lib/eac-setup
        mkdir -p "$state"
        ca_der=${eac.signingKey}/cachyos-eac-ca.der

        in_db() {
          local d
          for d in "$1"/DB/*.der; do cmp -s "$d" "$ca_der" && return 0; done
          return 1
        }
        export_keys() {
          rm -rf "$1"
          sbctl --disable-landlock --quiet export-enrolled-keys --dir "$1" >/dev/null
        }

        export_keys "$state/keys-before"
        if in_db "$state/keys-before"; then
          echo "CachyOS EAC CA is already in db"
        else
          echo "Appending the CachyOS EAC CA to the Secure Boot db (signed with your KEK)."
          read -r -p "Continue? [y/N] " answer
          [[ "$answer" == [yY]* ]] || die "aborted"
          sbctl enroll-keys --append --partial db --custom --ignore-immutable \
            || die "firmware rejected the db update, nothing changed"
          export_keys "$state/keys-after"
          in_db "$state/keys-after" || die "CA is not in db after enrolling"
          diff -r "$state/keys-before/PK" "$state/keys-after/PK" >/dev/null || die "PK changed, check $state"
          diff -r "$state/keys-before/KEK" "$state/keys-after/KEK" >/dev/null || die "KEK changed, check $state"
          echo "CA enrolled; PK and KEK unchanged (backups in $state)"
        fi

        num=$(eac_bootnum || true)
        if [ -z "$num" ]; then
          dev=$(findmnt -no SOURCE ${esp})
          efibootmgr --quiet --create-only --disk "/dev/$(lsblk -no PKNAME "$dev")" \
            --part "$(cat "/sys/class/block/$(basename "$dev")/partition")" \
            --label '${label}' --loader '${loaderPath}'
          num=$(eac_bootnum) || die "firmware entry not found after creating it"
        fi
        # Some firmware ignores BootNext for entries outside BootOrder; append it
        # behind everything so Limine stays first.
        order=$(efibootmgr | sed -n 's/^BootOrder: //p')
        if [[ ",$order," != *",$num,"* ]]; then
          efibootmgr --quiet --bootorder "$order,$num" || echo "warning: could not add Boot$num to BootOrder"
        fi
        echo "Firmware entry: Boot$num ${label}. Reboot into it with: eac-reboot"
      '';
    };

    reboot = pkgs.writeShellApplication {
      name = "eac-reboot";
      runtimeInputs = tools;
      text = ''
        ${signedByCachyos}
        ${findEntry}
        die() { echo "eac-reboot: $*" >&2; exit 1; }
        [ "$(id -u)" -eq 0 ] || exec sudo "$0" "$@"

        [ -f ${esp}/loader/entries/cachyos-eac.conf ] || die "no EAC boot entry, rebuild first"
        kernel=${esp}$(sed -n 's/^linux *//p' ${esp}/loader/entries/cachyos-eac.conf)
        signed_by_cachyos "$kernel" || die "$kernel is not signed by the CachyOS EAC CA alone"
        num=$(eac_bootnum) || die "firmware entry '${label}' missing, run eac-setup"

        efibootmgr --quiet --bootnum "$num" --active || true
        efibootmgr --quiet --bootnext "$num" || die "could not set BootNext"
        efibootmgr | grep -qx "BootNext: $num" || { efibootmgr --quiet --delete-bootnext || true; die "BootNext did not stick"; }
        # A blocked reboot must not leave BootNext set for some later reboot.
        systemctl reboot || { efibootmgr --quiet --delete-bootnext || true; die "reboot did not start"; }
      '';
    };

    rebootDesktop = pkgs.makeDesktopItem {
      name = "eac-reboot";
      desktopName = "Reboot into Easy Anti-Cheat";
      comment = "Restart once into the EAC boot (for Fortnite); save your work first";
      exec = "pkexec /run/current-system/sw/bin/eac-reboot";
      icon = "system-reboot";
      categories = [ "Game" ];
      keywords = [ "eac" "anticheat" "fortnite" "reboot" ];
    };
  in
  {
    specialisation.eac.configuration = {
      system.nixos.tags = [ "eac" ];
      boot.kernelPackages = lib.mkForce eac.linuxPackages;
      boot.kernelPatches = lib.mkForce [ ];
      # The nvidia module puts this package's .open (the signed modules) into
      # boot.extraModulePackages.
      hardware.nvidia.package = lib.mkForce eac.nvidia;

      security.lsm = lib.mkForce [ "landlock" "lockdown" "yama" "integrity" "bpf" ];
      # EAC checks these literally, so intel_iommu=on is required even on AMD
      # (where the kernel ignores it).
      boot.kernelParams = [
        "lockdown=integrity"
        "iommu.passthrough=0"
        "intel_iommu=on"
        "module.sig_enforce=1"
        "sysctl.kernel.kexec_load_disabled=1"
      ];
    };

    boot.loader.limine.extraInstallCommands = ''
      ${lib.getExe bootEntry}
    '';

    # sbctl's custom db, which `sbctl enroll-keys --custom` appends.
    systemd.tmpfiles.rules = [
      "d /var/lib/sbctl/keys/custom/db 0700 root root -"
      "C+ /var/lib/sbctl/keys/custom/db/cachyos-eac-ca.der - - - - ${eac.signingKey}/cachyos-eac-ca.der"
      # EAC's installer puts easyanticheat_eos (run through nix-ld) and its units here.
      "d /usr/local/bin 0755 root root -"
      "d /usr/lib/systemd/system/sockets.target.d 0755 root root -"
    ];

    system.extraDependencies = eac.sources;

    environment.systemPackages = [
      setup
      reboot
      rebootDesktop
      eac.eacStatus
      pkgs.efibootmgr
    ];
  };
}
