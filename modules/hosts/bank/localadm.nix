# localadm — the identity the pool's files are owned by (uid/gid 3000)
{
  flake.modules.nixos.bank = {
    users.groups.localadm.gid = 3000;
    users.users.localadm = {
      uid = 3000;
      group = "localadm";
      isSystemUser = true;
      description = "TrueNAS file-ownership identity (NFS all_squash target)";
    };
  };
}
