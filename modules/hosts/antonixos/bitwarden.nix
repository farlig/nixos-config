# Bitwarden desktop (nixpkgs build) as the SSH agent. xps13 runs the Flatpak
# instead (modules/hosts/xps13/bitwarden-flatpak.nix).
{
  flake.modules.homeManager.antonixos = { config, pkgs, lib, ... }: {
    home.packages = [
      pkgs.bitwarden-desktop
    ];

    home.sessionVariables = {
      SSH_AUTH_SOCK = "${config.home.homeDirectory}/.bitwarden-ssh-agent.sock";
    };

    programs.ssh = {
      enable = true;
      enableDefaultConfig = false;
      settings = {
        "*" = {
          IdentityAgent = "${config.home.homeDirectory}/.bitwarden-ssh-agent.sock";
          AddKeysToAgent = "yes";
          ServerAliveInterval = 60;
        };
      };
    };
  };
}
