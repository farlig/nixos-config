{ pkgs, lib, inputs, ... }:

# The graphical session shared by the desktop hosts: niri, its greeter, the
# file-chooser portal, fonts and the polkit agent. Pulled in by ./default.nix,
# so the headless server never gets it.
{
  programs.niri.enable = true;

  # We run our own file chooser (luciole, below) and don't want the nautilus
  # portal dependency pulled in.
  programs.niri.useNautilus = false;

  # Luciole, the file manager and file-chooser portal. Its package ships the
  # portal and the org.freedesktop.FileManager1 D-Bus service; making it the
  # default is done per-user in home/programs/luciole.nix. Trash and remote
  # locations (sftp/smb/WebDAV) go through GVfs, which its module leaves off.
  programs.luciole = {
    enable = true;
    package = inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default;
  };
  services.gvfs.enable = true;

  # The niri module doesn't enable the GPU stack. xps13 (Intel) relies on this;
  # antonixos overrides it with its own explicit hardware.graphics block.
  hardware.graphics.enable = lib.mkDefault true;

  # Phone integration (clipboard/files/notifications) over the LAN — no
  # bluetooth involved. Opens TCP+UDP 1714-1764 in the firewall. The tray
  # indicator is spawned from each host's niri config.
  programs.kdeconnect.enable = true;

  # Quiet, graphical boot. Desktop-only: the headless server keeps a plain
  # verbose console, so this does not belong in the shared boot.nix.
  boot.consoleLogLevel = 3;
  boot.kernelParams = [
    "quiet"
    "splash"
    "loglevel=3"
    "systemd.show_status=auto"
    "rd.udev.log_level=3"
    "udev.log_priority=3"
    "vt.global_cursor_default=0"
  ];
  boot.plymouth.enable = true;

  fonts.enableDefaultPackages = lib.mkDefault true;
  fonts.packages = with pkgs; [
    nerd-fonts.jetbrains-mono
    # Fallbacks so emoji and CJK render instead of tofu boxes.
    noto-fonts
    noto-fonts-color-emoji
    noto-fonts-cjk-sans
    # Microsoft fonts (Arial, Times New Roman, Calibri, Cambria, …) so Office
    # documents keep their layout instead of reflowing onto substitutes.
    corefonts
    vista-fonts
  ];

  services.displayManager.noctalia-greeter = {
    enable = true;
    greeter-args = "--session niri-session";
  };

  # noctalia's "sync wallpaper/colors to greeter" runs
  # `pkexec noctalia-greeter-apply-appearance` to copy the staged appearance
  # into /var/lib/noctalia-greeter. nixpkgs made the setuid pkexec wrapper
  # opt-in, so without this pkexec can't switch users at all.
  security.polkit.enablePkexecWrapper = true;

  # Authorize the greeter appearance-sync without a prompt. noctalia's auto_sync
  # runs `pkexec noctalia-greeter-apply-appearance` on every wallpaper/colour
  # change, and its action defaults to auth_admin — so it prompts each time. The
  # helper only copies the user's own appearance into the greeter state dir, so
  # granting it to the active local wheel session is low risk. noctalia's policy
  # annotates exec.path with the real store path, so pkexec binds this action by
  # id (not the org.freedesktop.policykit.exec fallback) — match it directly.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.noctalia.greeter.apply-appearance" &&
          subject.active && subject.local && subject.isInGroup("wheel")) {
        return polkit.Result.YES;
      }
    });
  '';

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

  # The niri module already sets config.niri.default = [ "gnome" "gtk" ] and adds
  # the gnome/gtk portals; it also points niri's FileChooser at gtk (because
  # useNautilus is off), so force that one to luciole, with gtk as fallback.
  xdg.portal = {
    extraPortals = [ inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default ];
    config = {
      common."org.freedesktop.impl.portal.FileChooser" = [ "luciole" "gtk" ];
      niri."org.freedesktop.impl.portal.FileChooser" = lib.mkForce [ "luciole" "gtk" ];
    };
  };

  # Previous file chooser: termfilechooser running yazi in kitty (its user
  # config is home/programs/termfilechooser.nix). Swap these in for the block
  # above to go back to it.
  # xdg.portal = {
  #   extraPortals = [ pkgs.xdg-desktop-portal-termfilechooser ];
  #   config = {
  #     common."org.freedesktop.impl.portal.FileChooser" = "termfilechooser";
  #     niri."org.freedesktop.impl.portal.FileChooser" = lib.mkForce "termfilechooser";
  #   };
  # };
}
