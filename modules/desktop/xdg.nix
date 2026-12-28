# The session's XDG setup: lowercase home directories and the default-app /
# URL-scheme handlers.
{
  flake.modules.homeManager.desktop = { config, ... }: {
    xdg.userDirs = {
      enable = true;
      createDirectories = true;
      download = "${config.home.homeDirectory}/downloads";
      videos = "${config.home.homeDirectory}/videos";
      pictures = "${config.home.homeDirectory}/pictures";
      documents = "${config.home.homeDirectory}/documents";
      projects = "${config.home.homeDirectory}/projects";
    };

    # URL-scheme handlers. Enabling xdg.mimeApps makes ~/.config/mimeapps.list a
    # read-only symlink into the store, so an app cannot register its own scheme at
    # runtime (Electron's setAsDefaultProtocolClient silently no-ops). Every scheme
    # the session should handle has to be listed here instead.
    xdg.mimeApps = {
      enable = true;
      defaultApplications = {
        # Helium is the browser (Chromium-based, so it also covers usevia.app's
        # WebHID, which Firefox lacks). firefox is still installed, and without
        # pinning these, xdg falls back to scanning desktop files and whichever
        # browser sorts first silently takes http/https/html.
        "x-scheme-handler/http" = "helium.desktop";
        "x-scheme-handler/https" = "helium.desktop";
        "text/html" = "helium.desktop";
        "application/xhtml+xml" = "helium.desktop";
        "x-scheme-handler/discord" = "equibop.desktop";
        "x-scheme-handler/spotify" = "spotify.desktop";
        "x-scheme-handler/claude-cli" = "claude-code-url-handler.desktop";
        "x-scheme-handler/grimoire" = "grimoire.desktop";
        "x-scheme-handler/bitwarden" = "bitwarden.desktop";
        "x-scheme-handler/com.epicgames.launcher" = "epic-games-launcher.desktop";
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document" = "writer.desktop";
        "application/msword" = "writer.desktop";
        "application/vnd.oasis.opendocument.text" = "writer.desktop";
      };
    };

    # Apps that re-register their URL scheme at launch replace mimeapps.list with
    # a real file. Overwriting it on activation keeps rebuilds from failing once
    # the .backup slot next to it is taken.
    xdg.configFile."mimeapps.list".force = true;
  };
}
