{ inputs, ... }:

# antonixos-only packages (gaming / secure-boot tooling).
{
  flake.modules.nixos.antonixos = { pkgs, ... }: {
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
    ];

    # Expose share/X11 (XKB layout data) on the system path.
    environment.pathsToLink = [ "/share/X11" ];
  };
}
