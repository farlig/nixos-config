# niri, the Wayland compositor, via nixpkgs' programs.niri module. That module
# is minimal, so the session pieces it leaves out are supplied here. Its config
# is raw KDL, one file per host (modules/hosts/<host>/config-<host>.kdl).
{
  flake.modules.nixos.desktop = { pkgs, lib, ... }: {
    programs.niri.enable = true;

    # We run our own file chooser (luciole) and don't want the nautilus portal
    # dependency pulled in.
    programs.niri.useNautilus = false;

    # The niri module doesn't enable the GPU stack. xps13 (Intel) relies on this;
    # antonixos overrides it with its own explicit hardware.graphics block.
    hardware.graphics.enable = lib.mkDefault true;

    # PolicyKit authentication agent for the niri session. nixpkgs' niri module
    # ships no agent, so GUI auth prompts (e.g. Bitwarden's auth_self
    # com.bitwarden.Bitwarden.unlock) need one running in the session. polkit-gnome
    # is GTK, so stylix themes its dialog and it avoids the Qt/Kvantum rendering
    # crash a KDE agent hits under this session's Kvantum style.
    systemd.user.services.polkit-gnome = {
      description = "polkit-gnome authentication agent";
      wantedBy = [ "niri.service" ];
      after = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
        Restart = "on-failure";
        RestartSec = 1;
        TimeoutStopSec = 10;
      };
    };

    # Cap how long the user session waits on a unit that ignores SIGTERM (e.g. a
    # leftover Proton winedevice.exe in Steam's scope) before SIGKILL at shutdown.
    systemd.user.settings.Manager.DefaultTimeoutStopSec = "15s";
  };
}
