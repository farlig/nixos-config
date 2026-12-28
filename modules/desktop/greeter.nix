# The noctalia greeter (login screen), launching the niri session.
{
  flake.modules.nixos.desktop = {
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
  };
}
