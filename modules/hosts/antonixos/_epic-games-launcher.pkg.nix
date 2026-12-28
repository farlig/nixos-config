{ lib, stdenvNoCC, fetchurl, dpkg, steam, writeShellScriptBin, symlinkJoin
, glib-networking, gst_all_1 }:

# Epic Games Launcher, Epic's official Linux .deb. It runs Windows games through
# its own GE-Proton/umu runtime, so it runs inside steam-run's FHS environment.
#
# That steam-run shares the host /tmp: EAC's installer unpacks itself into /tmp
# and then starts it with systemd-run outside the sandbox, which fails with
# "service installation failed with 203" when /tmp is private.
let
  version = "0.129.0";
  commit = "gd00e274";

  unwrapped = stdenvNoCC.mkDerivation {
    pname = "epic-games-launcher-unwrapped";
    inherit version;
    src = fetchurl {
      name = "EpicGamesLauncher-${version}-x86_64.deb";
      url = "https://content-download-egs.distro.on.epicgames.com/Builds/EGLv2/${version}%2B${commit}/Linux/EpicGamesLauncher-x86_64.deb";
      hash = "sha256-D5FkMIiRNiqvo3/W8OG5pxYjzop4G8yHWlGiTIJ0Ryk=";
    };
    nativeBuildInputs = [ dpkg ];
    unpackPhase = "dpkg-deb -x $src .";
    installPhase = "cp -a usr $out";
    dontFixup = true;
  };

  fhs = (steam.override {
    privateTmp = false;
    extraPkgs = p: with p; [
      webkitgtk_4_1 libsoup_3 libayatana-appindicator libsecret
      libgpg-error libgcrypt e2fsprogs gmp
    ];
  }).run;

  launcher = writeShellScriptBin "EpicGamesLauncher" ''
    # Updates come from this package; the launcher's self-updater can't write the store.
    export EGL_DISABLE_SELF_UPDATE=1
    export GIO_EXTRA_MODULES=${glib-networking}/lib/gio/modules''${GIO_EXTRA_MODULES:+:$GIO_EXTRA_MODULES}
    export GST_PLUGIN_SYSTEM_PATH_1_0=${lib.makeSearchPath "lib/gstreamer-1.0" [
      gst_all_1.gst-plugins-base gst_all_1.gst-plugins-good
    ]}
    exec ${fhs}/bin/steam-run ${unwrapped}/bin/EpicGamesLauncher "$@"
  '';
in
symlinkJoin {
  name = "epic-games-launcher-${version}";
  paths = [ launcher ];
  # The .deb's desktop entry (Exec=EpicGamesLauncher, com.epicgames.launcher
  # scheme) and icons.
  postBuild = ''
    mkdir -p $out/share
    ln -s ${unwrapped}/share/applications ${unwrapped}/share/icons $out/share/
  '';
  # The .deb, for system.extraDependencies: Epic's CDN only serves current builds.
  passthru.src = unwrapped.src;
  meta.license = lib.licenses.unfree;
}
