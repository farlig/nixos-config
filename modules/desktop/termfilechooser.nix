# Previous file chooser: xdg-desktop-portal-termfilechooser running yazi in
# kitty. Not imported anywhere: homeManager.termfilechooser is defined but
# unused. To switch back, import it into homeManager.desktop, replace the
# xdg.portal block in luciole.nix with the one below, and uncomment the
# portal-restart line in each config-<host>.kdl.
#
#   xdg.portal = {
#     extraPortals = [ pkgs.xdg-desktop-portal-termfilechooser ];
#     config = {
#       common."org.freedesktop.impl.portal.FileChooser" = "termfilechooser";
#       niri."org.freedesktop.impl.portal.FileChooser" = lib.mkForce "termfilechooser";
#     };
#   };
#
# xdg-desktop-portal-termfilechooser wired to yazi in kitty. A home-manager
# module: it writes into ~/.config and sets the session vars the portal reads.
{
  flake.modules.homeManager.termfilechooser = { lib, pkgs, ... }: {
    xdg.configFile."xdg-desktop-portal-termfilechooser/config" = {
      text = ''
        [filechooser]
        cmd=${pkgs.xdg-desktop-portal-termfilechooser}/share/xdg-desktop-portal-termfilechooser/yazi-wrapper.sh
      '';
    };

    home.sessionVariables = {
      TERMCMD = "${lib.getExe pkgs.kitty} -T 'termfilechooser' -e";
    };
  };
}
