# SSH — key-only, hardened
{
  flake.modules.nixos.bank = {
    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
      };
    };
    # anton's SSH public key. Password auth is off, so this is the only remote
    # access; console login on the physical machine is the fallback.
    users.users.anton.openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINZruSAPUJsVNFibcfUFw5yfqOqkSFut19mPMsHLVcjJ"
    ];

    # Headless box reached only by SSH key: anton has no local password, so let
    # wheel sudo without one (a password prompt would be unanswerable over a
    # key-only login).
    security.sudo.wheelNeedsPassword = false;
  };
}
