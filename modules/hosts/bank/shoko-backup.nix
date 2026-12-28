# Shoko — live config tree on the NVMe, mirrored nightly to the pool
# Shoko's SQLite DB is a random-IO workload and crawls on `vault` (spinning
# rust), so the whole ~5G .shoko tree lives on the NVMe root; the shoko compose
# stack binds /var/lib/shoko to the container's /home/shoko/.shoko, the path
# its settings-server.json expects. The NVMe has no redundancy and no
# snapshots, which the nightly mirror below buys back.
#
# 3001:3001 is the container's PUID/PGID. gid 3001 is the `apps` group in docker.nix;
# there is no uid 3001 user, so the owner is numeric — matching how these
# files are owned on the pool. 0770 keeps
# anton able to edit the tree over SSH via `apps`.
{
  flake.modules.nixos.bank = { pkgs, ... }: {
    systemd.tmpfiles.rules = [ "d /var/lib/shoko 0770 3001 3001 -" ];

    # The mirror's destination sits under vault/configs, so sanoid's existing
    # rules there snapshot it — that's where the version history comes from, and
    # why nothing needs adding to sanoid.nix.
    systemd.services.shoko-backup = {
      description = "Mirror Shoko's NVMe config tree back to the vault pool";
      startAt = "*-*-* 04:00:00";
      path = [ pkgs.sqlite pkgs.rsync ];
      serviceConfig.Type = "oneshot";
      # Don't write into a bare /mnt/vault if the pool failed to import. This is a
      # [Unit] key, so it belongs in unitConfig — systemd silently ignores it in
      # [Service] (i.e. under serviceConfig) and the guard would never fire.
      unitConfig.RequiresMountsFor = "/mnt/vault/configs/shoko-config";
      script = ''
        src=/var/lib/shoko/Shoko.CLI
        dst=/mnt/vault/configs/shoko-config/Shoko.CLI

        install -d -o 3001 -g 3001 -m 0770 "$dst/SQLite"

        # rsync of a live SQLite DB can catch the .db3 and its -wal at different
        # instants; `.backup` takes a read lock and emits a checkpointed
        # standalone copy instead, with no downtime for Shoko. Writing .tmp and
        # renaming keeps an hourly sanoid snapshot from catching a partial file.
        # Every *.db3 is copied rather than a fixed list: the file names come from
        # settings-server.json and the set of DBs differs between Shoko versions.
        shopt -s nullglob
        for path in "$src"/SQLite/*.db3; do
          db=$(basename "$path")
          sqlite3 "$path" ".backup '$dst/SQLite/$db.tmp'"
          chown 3001:3001 "$dst/SQLite/$db.tmp"
          mv -f "$dst/SQLite/$db.tmp" "$dst/SQLite/$db"
        done
        shopt -u nullglob

        # A .backup output is checkpointed, so a leftover WAL beside it is a
        # mismatched pair SQLite may refuse or misread at restore time.
        rm -f "$dst"/SQLite/*.db3-wal "$dst"/SQLite/*.db3-shm

        # Everything else. SQLite/ is excluded because the loop above owns it and
        # logs/ is churn with no restore value; --exclude also protects both dirs
        # on the destination from --delete.
        #
        # vault/configs is acltype=nfsv4 + aclmode=restricted, so chmod on a file
        # with an inherited ACL is EPERM even for root; modes come from the
        # inherited ACL instead. --no-perms keeps rsync from aborting each file
        # over that, but it still chmods new files/dirs and exits 23. Exit 23 is
        # accepted only when every error line is one of those chmod failures.
        err=$(mktemp)
        rc=0
        rsync -aH --no-perms --delete \
          --exclude='Shoko.CLI/SQLite/' \
          --exclude='Shoko.CLI/logs/' \
          /var/lib/shoko/ /mnt/vault/configs/shoko-config/ 2>"$err" || rc=$?
        other=$(grep -v \
          -e '^rsync: \[[a-z]*\] failed to set permissions on .*: Operation not permitted (1)$' \
          -e '^rsync error: some files/attrs were not transferred' "$err" || true)
        rm -f "$err"
        if [[ -n $other ]]; then printf '%s\n' "$other" >&2; fi
        if (( rc == 23 )) && [[ -z $other ]]; then rc=0; fi
        exit "$rc"
      '';
    };
  };
}
