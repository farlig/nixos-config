{
  description = "Anton's NixOS configurations";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";

    # The flake is a flake-parts module tree (dendritic pattern): every .nix
    # file under ./modules is a flake-parts module, loaded by import-tree.
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:vic/import-tree";

    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";

    # Declarative Flatpak management. Used for the apps that are only shipped
    # as Flatpaks (Bitwarden on xps13, the Flathub-only launchers on antonixos).
    nix-flatpak.url = "github:gmodena/nix-flatpak";

    # Prebuilt, weekly-updated nix-index database (nixos-unstable). Backs comma
    # (`,`) so it can run programs without installing them, with no local
    # `nix-index` run needed. Home-manager module in home/programs/comma.nix.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Helium browser, which nixpkgs does not package. This flake unpacks
    # upstream's prebuilt .deb the way nixpkgs packages Vivaldi/Brave; the
    # version it ships trails upstream, so check it when updating.
    helium = {
      url = "github:oxcl/nix-flake-helium-browser";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Grimoire, a Deadlock mod manager nixpkgs does not package. Built from
    # source by upstream's flake; updates come through the flake, not the app.
    grimoire = {
      url = "github:Slush97/grimoire";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    noctalia = {
      url = "github:noctalia-dev/noctalia";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Luciole, noctalia's Wayland file manager. No nixpkgs follows: its
    # packages are served from noctalia.cachix.org only when built against
    # luciole's own pinned nixpkgs.
    luciole.url = "github:noctalia-dev/luciole";
    noctalia-greeter = {
      url = "github:noctalia-dev/noctalia-greeter";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lazyvim = {
      url = "github:pfassina/lazyvim-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # Every .nix file under ./modules is a flake-parts module; paths containing
  # `/_` are skipped. Hosts are defined in modules/flake/hosts.nix.
  outputs = inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);

  # Binary caches are declared in modules/nixos/caches.nix, not in a `nixConfig`
  # block here. See the note in that file before adding one back for first-build
  # bootstrapping on a fresh machine.
}
