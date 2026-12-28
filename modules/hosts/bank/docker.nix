# Docker — runs the compose stacks
# Data-root defaults to /var/lib/docker on the fast NVMe root — deliberately
# NOT on the spinning `vault` pool. App config/data still lives under
# /mnt/vault/configs and /mnt/vault/data via each stack's bind mounts.
{
  flake.modules.nixos.bank = {
    virtualisation.docker.enable = true;
    # Weekly `docker system prune -f`: reclaims dangling images (the stacks pull
    # updated images over time), stopped containers and unused networks. Default
    # flags only — no --all, no --volumes — so images in use by running containers,
    # named volumes, and the bind mounts under /mnt/vault are all left untouched.
    virtualisation.docker.autoPrune.enable = true;
    # Let anton drive docker without sudo (merges with the groups in modules/base/users.nix).
    # `apps` is the gid the compose stacks run as (PUID/PGID 3001) — several
    # config trees under /mnt/vault/configs are owned
    # 3001:3001 and group-writable, so membership lets anton edit them over SSH
    # without sudo. Note this is distinct from localadm (3000), the NFS squash
    # identity in localadm.nix.
    users.groups.apps.gid = 3001;
    users.users.anton.extraGroups = [ "docker" "apps" ];
  };
}
