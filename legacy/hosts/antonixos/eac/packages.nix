{ lib, pkgs }:

# CachyOS's Easy Anti-Cheat Linux v2 build, used byte for byte. EAC only accepts
# a boot whose kernel, modules and boot manager carry CachyOS's signature alone,
# so nothing here rebuilds, strips, patches or re-signs those files.
#
# The kernel, its nvidia-open modules and the NVIDIA userspace move together: on a
# bump, update pkgver/pkgrel and both hashes, set nvidiaVersion to the package's
# `nvidia-utils=` dependency (`tar -xOf <nvidia-open pkg> .PKGINFO`), and replace
# kernel-config with the CONFIG_ lines of the matching -headers package's
# build/.config.
let
  inherit (pkgs) stdenvNoCC fetchurl zstd kmod;

  mirror = "https://mirror.cachyos.org/repo/x86_64/cachyos";
  pkgver = "7.3.7";
  pkgrel = "3";
  modDirVersion = "${pkgver}-${pkgrel}-cachyos-eac";
  nvidiaVersion = "620.85.02";

  # Unpack an Arch package's usr/ tree into $out, files untouched.
  unpackArch =
    { pname, version, src, install }:
    stdenvNoCC.mkDerivation {
      inherit pname version src;
      nativeBuildInputs = [ zstd ];
      dontConfigure = true;
      dontBuild = true;
      dontFixup = true;
      unpackPhase = ''tar --zstd -xf "$src"'';
      installPhase = install;
    };

  # The kernel's CONFIG_ lines, as the helper set NixOS modules query.
  kernelConfig = rec {
    values = builtins.listToAttrs (
      lib.concatMap (
        line:
        let
          m = builtins.match "CONFIG_([^=]+)=(.*)" line;
        in
        lib.optional (m != null) (lib.nameValuePair (builtins.elemAt m 0) (builtins.elemAt m 1))
      ) (lib.splitString "\n" (builtins.readFile ./kernel-config))
    );
    isSet = attr: values ? ${attr};
    getValue = attr: values.${attr} or null;
    isYes = attr: getValue attr == "y";
    isNo = attr: getValue attr == "n";
    isModule = attr: getValue attr == "m";
    isEnabled = attr: isModule attr || isYes attr;
    isDisabled = attr: !(isSet attr) || isNo attr;
  };

  # The prebuilt kernel in the shape of a nixpkgs kernel. The only files added
  # are depmod's indexes and an empty modules.cer for nixpkgs' module aggregator.
  kernel = stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "linux-cachyos-eac";
    version = pkgver;
    src = fetchurl {
      url = "${mirror}/linux-cachyos-eac-${pkgver}-${pkgrel}-x86_64.pkg.tar.zst";
      hash = "sha256-HwFpVfMGTW0ui8KSYP62ps7hXAXOqGVqk1t1kNNNTMM=";
    };
    nativeBuildInputs = [ zstd kmod ];
    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;
    unpackPhase = ''tar --zstd -xf "$src" usr/lib/modules'';
    installPhase = ''
      mkdir -p $out/lib/modules
      cp -a usr/lib/modules/${modDirVersion} $out/lib/modules/
      depmod -b $out ${modDirVersion}
      touch $out/lib/modules/${modDirVersion}/modules.cer
      ln -s lib/modules/${modDirVersion}/vmlinuz $out/bzImage
    '';

    passthru = {
      inherit modDirVersion;
      baseVersion = pkgver;
      kernelOlder = lib.versionOlder pkgver;
      kernelAtLeast = lib.versionAtLeast pkgver;
      target = "bzImage";
      buildDTBs = false;
      features = {
        efiBootStub = true;
        netfilterRPFilter = true;
        ia32Emulation = true;
      };
      configfile = ./kernel-config;
      config = kernelConfig;
      # NixOS routes boot.kernelPatches and kernel features through
      # kernel.override. A patched kernel would be a rebuilt, unsigned one.
      override =
        args:
        let
          given = if builtins.isFunction args then args { } else args;
        in
        if (given.kernelPatches or [ ]) != [ ] then
          throw "linux-cachyos-eac is CachyOS's signed binary and cannot take boot.kernelPatches"
        else
          finalAttrs.finalPackage;
    };

    meta = {
      description = "CachyOS kernel for Easy Anti-Cheat Linux v2 (prebuilt, CachyOS-signed)";
      license = lib.licenses.gpl2Only;
      platforms = [ "x86_64-linux" ];
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    };
  });

  # nvidia*.ko.zst signed at CachyOS build time. The empty .ko.cer files are
  # what nixpkgs' module aggregator concatenates for out-of-tree modules.
  nvidiaModules = unpackArch {
    pname = "linux-cachyos-eac-nvidia-open";
    version = "${pkgver}-${pkgrel}";
    src = fetchurl {
      url = "${mirror}/linux-cachyos-eac-nvidia-open-${pkgver}-${pkgrel}-x86_64.pkg.tar.zst";
      hash = "sha256-3/l5p9AWC3tlnOW2xQ3ph7cXsAZ+ZGPOTxk/2hcqjfA=";
    };
    install = ''
      mkdir -p $out && cp -a usr/lib $out/
      for m in $out/lib/modules/*/extramodules/*.ko.zst; do touch "''${m%.zst}.cer"; done
    '';
  };

  # NVIDIA userspace at the version the signed modules were built for. nixpkgs
  # builds kernel modules only in passthru, so `.open` is swapped for CachyOS's.
  nvidia =
    (pkgs.linuxPackages.nvidiaPackages.mkDriver {
      version = nvidiaVersion;
      sha256_64bit = "sha256-fk2KHmkMo9S5vVZQ0ZRQuGTvlw600Kizp038uEOV5TQ=";
      # Never fetched (.open is replaced), but non-null so the GSP firmware is
      # extracted from the .run.
      openSha256 = lib.fakeHash;
      settingsSha256 = "sha256-FNI2CPrH4Bwde4lHH4jiR8veuZLkz9mzJqnYfRRkMws=";
      persistencedSha256 = "sha256-VpnStvOPKS7teaUY3enObBuDSaS4F1p71ZyXBV8T8as=";
    }).overrideAttrs
      (old: {
        passthru = old.passthru // {
          open = nvidiaModules;
        };
      });

  linuxPackages = lib.makeExtensible (self: {
    inherit kernel;
    inherit (pkgs) stdenv;
    kernelAtLeast = lib.versionAtLeast pkgver;
    kernelOlder = lib.versionOlder pkgver;
    # Only so hardware.nvidia's default evaluates; the package is set explicitly.
    inherit (pkgs.linuxPackages) nvidiaPackages;
  });

  # CachyOS's systemd-boot, signed by the CachyOS EAC CA.
  systemdBoot = unpackArch {
    pname = "systemd-boot-cachyos-signed";
    version = "262.2_1-1";
    src = fetchurl {
      url = "${mirror}/systemd-boot-cachyos-signed-262.2_1-1-x86_64.pkg.tar.zst";
      hash = "sha256-VVOov5qZydkkFEFOmRT7A1YIrr8AnDea8NNnJXqt/KY=";
    };
    install = "install -Dm644 usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed $out/systemd-bootx64.efi";
  };

  # The CachyOS EAC CA, as PEM (for sbverify) and DER (for sbctl's custom db).
  signingKey = unpackArch {
    pname = "cachyos-eac-signing-key";
    version = "1-2";
    src = fetchurl {
      url = "${mirror}/cachyos-eac-signing-key-1-2-any.pkg.tar.zst";
      hash = "sha256-qnr47+0KwggYoPxCMiFQckI3arqzJJusQVJN3ztLxI0=";
    };
    install = ''
      install -Dm644 -t $out usr/share/cachyos-eac/cachyos-eac-ca.crt usr/share/cachyos-eac/cachyos-eac-ca.der
    '';
  };

  # CachyOS's own eac-status check, unmodified, pointed at the CA in the store.
  settings = unpackArch {
    pname = "cachyos-settings-eac-status";
    version = "1.4.9-1";
    src = fetchurl {
      name = "cachyos-settings-1.4.9-1-any.pkg.tar.zst";
      url = "${mirror}/cachyos-settings-1%3A1.4.9-1-any.pkg.tar.zst";
      hash = "sha256-fY+B6bRuBeSqERsZX7mZRXn6NBmD0L++ESOrJMyA8Cw=";
    };
    install = "install -Dm755 usr/bin/eac-status $out/bin/eac-status";
  };
  eacStatus =
    pkgs.runCommand "eac-status" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
      makeWrapper ${pkgs.bash}/bin/bash $out/bin/eac-status \
        --add-flags ${settings}/bin/eac-status \
        --set-default EAC_CA ${signingKey}/cachyos-eac-ca.crt \
        --prefix PATH : ${
          lib.makeBinPath (
            with pkgs;
            [
              coreutils gnugrep gnused gawk gzip diffutils openssl util-linux
              sbctl sbsigntool tpm2-tools systemd glibc.bin
            ]
          )
        }
    '';
in
{
  inherit kernel linuxPackages nvidia nvidiaModules systemdBoot signingKey eacStatus;
  # The downloaded packages. CachyOS's mirror only keeps the current version,
  # so these are kept in the store for rebuilds after a nixpkgs bump.
  sources = map (p: p.src) [ kernel nvidiaModules systemdBoot signingKey settings ];
}
