{ pkgs, inputs, ... }:

# Luciole as the default file manager. The package, its file-chooser portal and
# GVfs are system-level (modules/nixos/desktop.nix); this makes it the handler
# for folders and archives, and the org.freedesktop.FileManager1 service that
# apps call for "show in folder".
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
}
