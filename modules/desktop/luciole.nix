{ inputs, ... }:

# Luciole, the file manager and file-chooser portal. Its package ships the
# portal and the org.freedesktop.FileManager1 D-Bus service. System side: the
# program, GVfs (trash and remote locations — sftp/smb/WebDAV — which its
# module leaves off) and the portal routing. Home side: the default handler for
# folders and archives, and the FileManager1 service apps call for "show in
# folder".
{
  flake.modules.nixos.desktop = { pkgs, lib, ... }: {
    programs.luciole = {
      enable = true;
      package = inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default;
    };
    services.gvfs.enable = true;

    # The niri module already sets config.niri.default = [ "gnome" "gtk" ] and adds
    # the gnome/gtk portals; it also points niri's FileChooser at gtk (because
    # useNautilus is off), so force that one to luciole, with gtk as fallback.
    # modules/desktop/termfilechooser.nix holds the alternative.
    xdg.portal = {
      extraPortals = [ inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default ];
      config = {
        common."org.freedesktop.impl.portal.FileChooser" = [ "luciole" "gtk" ];
        niri."org.freedesktop.impl.portal.FileChooser" = lib.mkForce [ "luciole" "gtk" ];
      };
    };
  };

  flake.modules.homeManager.desktop = { pkgs, ... }:
  let
    luciole = inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default;
    desktop = "dev.noctalia.luciole.desktop";
  in
  {
    imports = [ inputs.luciole.homeModules.default ];

    programs.luciole.enable = true;

    # Every type Luciole's desktop entry declares.
    xdg.mimeApps.defaultApplications = {
      "inode/directory" = desktop;
      "application/zip" = desktop;
      "application/x-tar" = desktop;
      "application/x-7z-compressed" = desktop;
      "application/vnd.rar" = desktop;
      "application/x-rar" = desktop;
      "application/x-rar-compressed" = desktop;
      "application/x-compressed-tar" = desktop;
      "application/x-bzip2-compressed-tar" = desktop;
      "application/x-bzip-compressed-tar" = desktop;
      "application/x-xz-compressed-tar" = desktop;
      "application/x-zstd-compressed-tar" = desktop;
      "application/gzip" = desktop;
      "application/x-bzip2" = desktop;
      "application/x-xz" = desktop;
      "application/zstd" = desktop;
    };

    # Luciole's FileManager1 service file is named after itself so it doesn't
    # clash with other file managers'; when several provide the name, the bus
    # picks one. A copy under the generic name in the user's data dir wins.
    xdg.dataFile."dbus-1/services/org.freedesktop.FileManager1.service".source =
      "${luciole}/share/dbus-1/services/dev.noctalia.luciole.FileManager1.service";
  };
}
