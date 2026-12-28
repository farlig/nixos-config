# Release the system and home configurations were first written against.
# Host-agnostic; don't bump casually.
{
  flake.modules.nixos.base.system.stateVersion = "26.05";
  flake.modules.homeManager.base.home.stateVersion = "26.05";
}
