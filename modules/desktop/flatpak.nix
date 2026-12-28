{ inputs, ... }:

# Flatpak on the desktop hosts, for apps only shipped on Flathub (declared
# per host with services.flatpak.packages via nix-flatpak).
{
  flake.modules.nixos.desktop = {
    services.flatpak.enable = true;
  };

  flake.modules.homeManager.desktop = {
    imports = [ inputs.nix-flatpak.homeManagerModules.nix-flatpak ];

    # Flathub content is not tracked by flake.lock, so a lockfile bump never moves
    # a Flatpak. Upgrade the declared apps on every rebuild instead (nix-flatpak
    # appends --or-update to its install commands). Apps pinned to a commit hash
    # are exempt; we pin none.
    services.flatpak.update.onActivation = true;
  };
}
