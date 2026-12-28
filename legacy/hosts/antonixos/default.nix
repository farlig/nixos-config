{ config, pkgs, inputs, ... }:

# antonixos — the desktop. Everything here is specific to this machine;
# shared configuration lives in ../../modules/nixos.
let
  epic-games-launcher = pkgs.callPackage ./epic-games-launcher.nix { };
in
{
  imports = [
    ../../modules/nixos
    ./hardware-configuration.nix
    ./udev.nix
    ./eac
  ];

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

  # Keyboard layout for this machine (console keymap is shared in locale.nix).
  services.xserver.xkb = {
    layout = "eu";
    variant = "";
  };

  # Desktop-only packages (gaming / secure-boot tooling).
  environment.systemPackages = with pkgs; [
    protontricks
    winetricks
    protonup-qt
    inputs.grimoire.packages.${pkgs.stdenv.hostPlatform.system}.default # Deadlock mod manager
    prismlauncher # modded Minecraft launcher (imports CurseForge/Modrinth packs)
    nyaa # TUI for browsing/downloading torrents from nyaa.si
    sbctl
    xkeyboard_config # XKB layout data at a stable path, for foreign binaries
    desktop-file-utils # update-desktop-database, which desktop apps shell out to
    epic-games-launcher
    (callPackage ./server-picker-x.nix {
      iptables = config.networking.firewall.package;
    })
  ];

  system.extraDependencies = [ epic-games-launcher.src ];

  # Expose share/X11 (XKB layout data) on the system path.
  environment.pathsToLink = [ "/share/X11" ];

  # Boosted virtual source for the Audeze Maxwell mic. Its hardware capture
  # level tops out at -1 dB, so the extra gain is applied in software; the
  # mixer's "Gain 1" is linear (2.0 ≈ +6 dB). Pick "Audeze Maxwell Mic
  # (boosted)" as the default input.
  services.pipewire.extraConfig.pipewire."91-maxwell-mic-boost" = {
    "context.modules" = [{
      name = "libpipewire-module-filter-chain";
      args = {
        "node.description" = "Audeze Maxwell Mic (boosted)";
        "media.name" = "Audeze Maxwell Mic (boosted)";
        "audio.channels" = 1;
        "audio.position" = [ "MONO" ];
        # mixer has 8 inputs, so the graph's ports must be named explicitly.
        "filter.graph" = {
          nodes = [{
            type = "builtin";
            name = "gain";
            label = "mixer";
            control."Gain 1" = 2.0;
          }];
          inputs = [ "gain:In 1" ];
          outputs = [ "gain:Out" ];
        };
        "capture.props" = {
          "node.name" = "capture.maxwell_mic_boost";
          "node.passive" = true;
          "target.object" = "alsa_input.usb-Audeze_LLC_Audeze_Maxwell_Dongle_0000000000000000-01.mono-fallback";
        };
        "playback.props" = {
          "node.name" = "maxwell_mic_boost";
          "media.class" = "Audio/Source";
        };
      };
    }];
  };

  # Bluetooth (controllers, headphones). upower stays laptop-only.
  hardware.bluetooth.enable = true;

  # Flatpak — for the Twintail Launcher (anime-game launcher) from Flathub, which
  # isn't packaged in nixpkgs. The app and its flathub remote are declared via
  # nix-flatpak in home/programs/twintail.nix (imported for antonixos in
  # home/default.nix).
  services.flatpak.enable = true;

  # Loader and library set for unpatched foreign binaries (AppImages, vendor
  # blobs), which run as ordinary processes rather than in an FHS sandbox.
  #
  # The list is long because bundlers deliberately ship none of the libraries
  # they expect every distro to have — the C++ runtime, X11, GL/GBM/Vulkan, xkb,
  # fontconfig, the glib/GTK stack — so the host supplies those plus everything
  # they pull in transitively (fribidi, gnutls, gmp, …). nix-ld's own default
  # covers systemd and nix only, which is enough for CLI tools and nothing else.
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      stdenv.cc.cc.lib glib gtk3 cairo pango gdk-pixbuf harfbuzz atk
      at-spi2-core at-spi2-atk dbus systemdLibs util-linux
      fontconfig freetype expat libxml2 libsecret nss nspr sqlite icu
      libdrm mesa libgbm libGL libglvnd libGLU vulkan-loader libepoxy libva
      pipewire libxkbcommon wayland alsa-lib libpulseaudio openssl curl zlib
      libgcrypt libgpg-error fribidi libthai libdatrie libselinux pcre2 libffi
      graphite2 brotli zstd xz bzip2 libjpeg libpng libwebp libtiff libnotify
      gnutls libtasn1 p11-kit nghttp2 libpsl libidn2 libunistring krb5 keyutils
      gmp nettle e2fsprogs libcap
      libX11 libXext libXrender libXrandr libXi
      libXcursor libXfixes libXtst libxcb libXScrnSaver
      libXcomposite libXdamage libxshmfence libICE libSM
    ];
  };

  programs.steam = {
    enable = true;
    extraCompatPackages = [ pkgs.proton-ge-bin ];
    gamescopeSession.enable = true;
  };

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
}
