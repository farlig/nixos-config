{ pkgs, inputs, hostName, ... }:

let
  # Discord webhook notifier — the box's only alerting channel.
  # smartd (disk health) and ZED (ZFS pool events) both invoke this; it detects
  # which one by the env vars they set and formats a Discord message. The webhook
  # URL is a secret, so it is NOT baked into the store/repo: it is read at runtime
  # from a root-only file provisioned by hand on the box (see the alerting section
  # below for the one-line setup). If that file is missing the script no-ops
  # rather than failing the caller.
  discord-alert = pkgs.writeShellApplication {
    name = "discord-alert";
    # discord.sh (nixpkgs `discord-sh`) does the webhook POST + embed JSON; its
    # wrapper already bundles curl/jq. This script just reads the secret, works
    # out which caller invoked it, and builds the embed args.
    runtimeInputs = with pkgs; [ discord-sh coreutils ];
    text = ''
      webhook_file=/etc/discord-alert.webhook

      if [[ ! -r "$webhook_file" ]]; then
        echo "discord-alert: $webhook_file missing or unreadable; skipping" >&2
        exit 0
      fi
      url=$(tr -d '[:space:]' < "$webhook_file")
      if [[ -z "$url" ]]; then
        echo "discord-alert: webhook file is empty; skipping" >&2
        exit 0
      fi

      host=$(uname -n)

      # discord.sh has no read-webhook-from-file option, so pass the URL we read.
      # Embed description caps at 4096 chars; keep a margin. Colour = severity.
      args=( --webhook-url="$url" --username "bank ($host)" --timestamp )

      if [[ -n "''${SMARTD_MESSAGE:-}" ]]; then
        # smartd -M exec: a disk health warning. Orange bar.
        args+=( --title "⚠️ SMART warning" --color "0xE67E22" )
        args+=( --description "''${SMARTD_MESSAGE:0:3900}" )
        [[ -n "''${SMARTD_DEVICESTRING:-}" ]] && args+=( --field "Device;''${SMARTD_DEVICESTRING};true" )
        [[ -n "''${SMARTD_FAILTYPE:-}" ]] && args+=( --field "Failure;''${SMARTD_FAILTYPE};true" )
      elif [[ -n "''${ZEVENT_EID:-}" || -n "''${ZEVENT_SUBCLASS:-}" ]]; then
        # ZED as ZED_EMAIL_PROG: message on stdin, context in ZEVENT_*. Red bar.
        body="(no details)"
        [[ ! -t 0 ]] && body=$(cat)
        args+=( --title "🛑 ZFS ''${ZEVENT_SUBCLASS:-event}" --color "0xE74C3C" )
        args+=( --description "''${body:0:3900}" )
        [[ -n "''${ZEVENT_POOL:-}" ]] && args+=( --field "Pool;''${ZEVENT_POOL};true" )
        [[ -n "''${ZEVENT_EID:-}" ]] && args+=( --field "Event ID;''${ZEVENT_EID};true" )
      else
        # Manual test: `sudo discord-alert ["title"] ["body"]`. Blue bar.
        body="Test notification from $host"
        [[ -n "''${2:-}" ]] && body="$2"
        [[ -z "''${2:-}" && ! -t 0 ]] && body=$(cat)
        args+=( --title "''${1:-🔔 test alert}" --color "0x3498DB" --description "''${body:0:3900}" )
      fi

      if ! discord.sh "''${args[@]}" >/dev/null; then
        echo "discord-alert: discord.sh failed to send" >&2
      fi
      exit 0
    '';
  };

  # Shared smartd directive string: monitor everything (-a), enable offline
  # testing (-o on), schedule short self-tests daily @02:00 and a long test
  # monthly on the 1st @03:00 (a full-surface long test is a ~day-long scan on
  # 18TB disks, so monthly — staggered two weeks off the mid-month scrub below —
  # not weekly), and on any warning run discord-alert instead of mailing (-M exec
  # replaces the default mailer, so no MTA is needed). -m root only sets
  # $SMARTD_ADDRESS for the script; smartd sends no mail of its own.
  smartdOpts = "-a -o on -s (S/../.././02|L/../01/./03) -m root -M exec ${discord-alert}/bin/discord-alert";
in

# bank — the home server. Headless: it imports the host-agnostic base (NOT
# ../../modules/nixos, which is the desktop bundle) and layers ZFS, Docker, NFS
# and snapshots on top. docs/truenas-migration.md holds the install runbook for
# rebuilding the box from scratch.
{
  imports = [
    ../../modules/nixos/base.nix
    ./hardware-configuration.nix
    inputs.home-manager.nixosModules.home-manager
  ];

  networking.hostName = "bank";
  # Required by ZFS to detect pool ownership; unique per machine, keep stable.
  networking.hostId = "9d67a92d";

  # Bootloader: systemd-boot on the NVMe. Root is plain ext4 there; ZFS is used
  # only for the data pool below.
  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;

  # Stock kernel — ZFS needs a kernel it has a matching module for, so NOT the
  # CachyOS kernel used on antonixos. The nixpkgs default tracks a ZFS-supported
  # series; leave it unset unless a rebuild complains, then pin an LTS here.

  ### ZFS — the data pool `vault` #############################################
  boot.supportedFilesystems = [ "zfs" ];
  # Import the data pool at boot; its datasets carry their own mountpoints under
  # /mnt/vault, set on the pool itself rather than declared here.
  boot.zfs.extraPools = [ "vault" ];
  # Don't force-import a pool that wasn't cleanly exported (guards against
  # importing disks still claimed by another system). This is the 26.11 default.
  boot.zfs.forceImportRoot = false;
  services.zfs.autoScrub.enable = true;
  # Scrub mid-month rather than the "monthly" default (1st @00:00): the SMART
  # long test already runs on the 1st, so staggering the scrub to the 15th means
  # the disks never do both full-surface passes at once, and vault gets a deep
  # integrity check ~every two weeks (scrub / long-test alternating).
  services.zfs.autoScrub.interval = "*-*-15 03:00:00";
  # No-op on this all-HDD pool (HDDs don't support TRIM; the service errors are
  # swallowed) — kept enabled purely to future-proof an eventual SSD pool. The
  # NVMe ext4 root is trimmed separately by services.fstrim (on by default).
  services.zfs.trim.enable = true;

  ### Snapshots ###############################################################
  # There is no replication target: snapshots are the only copies and they live
  # on the same pool. Worth adding syncoid to an offsite pool.
  #
  # Heads up: sanoid ships a built-in `template_default` (hourly=48, daily=90,
  # monthly=6). A dataset section only *overrides* the keys it names, so a
  # bare `daily = N` silently inherits hourly=48 and monthly=6. Zero out the
  # periods you don't want explicitly, as done below.
  services.sanoid = {
    enable = true;
    datasets = {
      # App config/data: recursive, ~2 weeks of daily (plus the inherited
      # default hourly/monthly). vaultwarden below is carved out with its own
      # policy and overrides this recursive rule for that child dataset.
      "vault/configs" = {
        recursive = true;
        autosnap = true;
        autoprune = true;
        daily = 14;
      };
      # Vaultwarden holds the live password vault (bind-mounted to the
      # container as /data) — worth keeping finer-grained than everything else.
      # An explicit child entry overrides the recursive vault/configs rule above
      # (sanoid's `recursive = yes` mode lets a named child define its own
      # policy). A tapering pyramid: hourly for a month of fine-grained recovery
      # from accidental edits, daily for a quarter, monthly out to a year.
      # Deliberately NOT kept forever: a vault is a secrets store, so an
      # unbounded snapshot would retain deleted credentials/keys indefinitely
      # and quietly defeat their deletion. A year covers every realistic
      # "restore that entry" window and then ages out.
      "vault/configs/vaultwarden" = {
        autosnap = true;
        autoprune = true;
        hourly = 720; # 30 days * 24
        daily = 90;   # 3 months
        monthly = 12; # 1 year, then aged out
      };
      # Bulk media/torrents: re-downloadable, so one week of daily snapshots is
      # plenty. hourly/monthly are zeroed explicitly, or template_default's
      # 48 hourly + 6 monthly would be inherited.
      "vault/data" = {
        autosnap = true;
        autoprune = true;
        hourly = 0;
        daily = 7;
        monthly = 0;
      };
    };
  };

  ### Health alerting — Discord webhook #######################################
  # One-time setup on the box (the URL is a secret, kept out of git/store):
  #   umask 077 && printf '%s' 'https://discord.com/api/webhooks/…' \
  #     > /etc/discord-alert.webhook
  # (root:root 0600). Test end-to-end once it's in place:
  #   sudo discord-alert "bank alerting online" "smartd + ZED wired up"
  # Both smartd and ZED funnel through the `discord-alert` script defined above.

  # SMART — disk health. autodetect is on by default, so every disk is watched;
  # defaults.autodetected inherits defaults.monitored, but set both explicitly so
  # the -M exec hook applies no matter how a device gets picked up.
  services.smartd = {
    enable = true;
    defaults.monitored = smartdOpts;
    defaults.autodetected = smartdOpts;
  };

  # ZFS — pool events. ZED's stock notify zedlets (statechange/data/scrub_finish)
  # dispatch through zed_notify_email, which runs ZED_EMAIL_PROG with the message
  # on stdin. Point that at discord-alert instead of a mailer (enableMail stays
  # off, so no sendmail/assertion). VERBOSE=0 means only faults, data errors and
  # *failed* scrubs alert — a clean scrub stays silent. ADDR must be set or the
  # email path short-circuits; OPTS=@ADDRESS@ avoids passing the (quote-fragile)
  # subject as an argument — the script builds its title from ZEVENT_* instead.
  services.zfs.zed.settings = {
    ZED_EMAIL_ADDR = [ "root" ];
    ZED_EMAIL_PROG = "${discord-alert}/bin/discord-alert";
    ZED_EMAIL_OPTS = "@ADDRESS@";
    ZED_NOTIFY_INTERVAL_SECS = 3600;
    ZED_NOTIFY_VERBOSE = false;
  };

  ### Storage status web UI ###################################################
  # Scrutiny — SMART/disk-health dashboard with history — runs as a Docker
  # compose stack, not through this module: the stack uses the Staros-Labs fork,
  # which adds the ZFS pool monitoring the nixpkgs module's image lacks. The
  # container publishes the web UI on host port 8083, the port Caddy and the
  # firewall rule below expect. The module block below stays as a fallback: its
  # InfluxDB data lives at /var/lib/influxdb2 (a StateDirectory NixOS never
  # garbage-collects), so enabling it brings the dashboard back with its history.
  # services.scrutiny = {
  #   enable = true;
  #   influxdb.enable = true;          # bundled InfluxDB2 backend on localhost:8086
  #   collector.enable = true;         # runs smartctl periodically, POSTs to the web app
  #   collector.schedule = "*-*-* *:00:00"; # hourly (default is once daily at midnight)
  #   settings.web.listen.port = 8083; # 8080 is in use on bank
  # };

  # Reachable over Tailscale (bank:8083) and to the Caddy container. The port is
  # served by the scrutiny Docker container.
  networking.firewall.allowedTCPPorts = [ 8083 ];

  ### Docker — runs the compose stacks ########################################
  # Data-root defaults to /var/lib/docker on the fast NVMe root — deliberately
  # NOT on the spinning `vault` pool. App config/data still lives under
  # /mnt/vault/configs and /mnt/vault/data via each stack's bind mounts.
  virtualisation.docker.enable = true;
  # Weekly `docker system prune -f`: reclaims dangling images (the stacks pull
  # updated images over time), stopped containers and unused networks. Default
  # flags only — no --all, no --volumes — so images in use by running containers,
  # named volumes, and the bind mounts under /mnt/vault are all left untouched.
  virtualisation.docker.autoPrune.enable = true;
  # Cap the systemd journal at 5G (it defaults to ≤10% of the fs, ~90G here).
  services.journald.settings.Journal.SystemMaxUse = "5G";
  # Let anton drive docker without sudo (merges with the groups in users.nix).
  # `apps` is the gid the compose stacks run as (PUID/PGID 3001) — several
  # config trees under /mnt/vault/configs are owned
  # 3001:3001 and group-writable, so membership lets anton edit them over SSH
  # without sudo. Note this is distinct from localadm (3000), the NFS squash
  # identity below.
  users.groups.apps.gid = 3001;
  users.users.anton.extraGroups = [ "docker" "apps" ];

  ### Shoko — live config tree on the NVMe, mirrored nightly to the pool ######
  # Shoko's SQLite DB is a random-IO workload and crawls on `vault` (spinning
  # rust), so the whole ~5G .shoko tree lives on the NVMe root; the shoko compose
  # stack binds /var/lib/shoko to the container's /home/shoko/.shoko, the path
  # its settings-server.json expects. The NVMe has no redundancy and no
  # snapshots, which the nightly mirror below buys back.
  #
  # 3001:3001 is the container's PUID/PGID. gid 3001 is the `apps` group above;
  # there is no uid 3001 user, so the owner is numeric — matching how these
  # files are owned on the pool. 0770 keeps
  # anton able to edit the tree over SSH via `apps`.
  systemd.tmpfiles.rules = [ "d /var/lib/shoko 0770 3001 3001 -" ];

  # The mirror's destination sits under vault/configs, so sanoid's existing
  # rules there snapshot it — that's where the version history comes from, and
  # why nothing needs adding to services.sanoid above.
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

  ### AMP — daily copy of each instance's newest backup to the pool ##########
  # AMP writes its backups next to each instance on the NVMe root (the
  # minecraft-server stack's ampdata bind mount), which has no redundancy. Once
  # a day the newest finished zip of every instance is copied to vault and the
  # copies are pruned to the newest 7 per instance. Pruning goes by count, not
  # age, so a stopped instance that makes no new backups keeps its last 7.
  # The destination is under vault/data, whose sanoid policy keeps 7 daily
  # snapshots, so a pruned copy stays recoverable from a snapshot for a week.
  systemd.services.amp-backup = {
    description = "Copy AMP's newest instance backups to the vault pool";
    startAt = "*-*-* 04:30:00";
    serviceConfig.Type = "oneshot";
    unitConfig.RequiresMountsFor = "/mnt/vault/data";
    script = ''
      src=/home/anton/stacks/minecraft-server/ampdata/.ampdata/instances
      dst=/mnt/vault/data/backups/amp
      keep=7

      shopt -s nullglob
      for dir in "$src"/*/Backups; do
        instance=$(basename "$(dirname "$dir")")
        # AMP builds a backup in .staging and moves the zip in when it's done,
        # so a top-level zip is always complete. Names start with a timestamp.
        zips=( "$dir"/*.zip )
        (( ''${#zips[@]} )) || continue
        newest=$(printf '%s\n' "''${zips[@]}" | sort | tail -n 1)
        name=$(basename "$newest")

        out="$dst/$instance"
        install -d -o 3001 -g 3001 -m 0770 "$out"
        if [[ ! -e "$out/$name" ]]; then
          cp "$newest" "$out/$name.tmp"
          chown 3001:3001 "$out/$name.tmp"
          mv "$out/$name.tmp" "$out/$name"
        fi

        copies=( "$out"/*.zip )
        if (( ''${#copies[@]} > keep )); then
          printf '%s\n' "''${copies[@]}" | sort | head -n -"$keep" | xargs -r rm -f
        fi
      done
    '';
  };

  ### Tailscale subnet router — advertise the home LAN to the tailnet ########
  # Lets remote tailnet nodes reach the 192.168.1.0/24 home network *through*
  # bank. `useRoutingFeatures = "server"` just enables IP forwarding (additive);
  # extraSetFlags runs `tailscale set` in place (no reconnect), so deploying this
  # won't drop an existing SSH session. The route must still be approved once in
  # the admin console (Machines → bank → Edit route settings) before it carries
  # traffic. Nodes physically on 192.168.1.0/24 should NOT --accept-routes, or
  # they'd send their own LAN traffic back through the tunnel.
  services.tailscale.useRoutingFeatures = "server";
  services.tailscale.extraSetFlags = [ "--advertise-routes=192.168.1.0/24" ];

  ### NFS server — the three exports ##########################################
  # all_squash maps every client to the per-export anon identity, matching the
  # on-disk ownership of each tree so clients can create AND delete files
  # (deletion needs write on the *parent dir*, so the squash id must own it):
  #   data     -> 3001:3001 (apps)     — its contents are owned by the stacks
  #   configs  -> 3001:3001 (apps)     — mostly stack-owned; root-owned subtrees
  #                                       stay read-only over NFS by design
  #   localadm -> 3000:3000 (localadm) — that home is genuinely 3000-owned
  # Clients are the Tailscale CGNAT range.
  services.nfs.server = {
    enable = true;
    exports = ''
      /mnt/vault/data          100.64.0.0/10(rw,sec=sys,all_squash,anonuid=3001,anongid=3001,no_subtree_check)
      /mnt/vault/configs       100.64.0.0/10(rw,sec=sys,all_squash,anonuid=3001,anongid=3001,no_subtree_check)
      /mnt/vault/home/localadm 100.64.0.0/10(rw,sec=sys,all_squash,anonuid=3000,anongid=3000,subtree_check)
    '';
  };

  ### localadm — the identity the pool's files are owned by (uid/gid 3000) ####
  users.groups.localadm.gid = 3000;
  users.users.localadm = {
    uid = 3000;
    group = "localadm";
    isSystemUser = true;
    description = "TrueNAS file-ownership identity (NFS all_squash target)";
  };

  ### SSH — key-only, hardened ################################################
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

  # Lean home-manager profile: zsh (headless variant), nvim and yazi only — no
  # GUI/theming. The desktop hosts wire this via modules/nixos/home-manager.nix
  # pointed at home/default.nix; bank points at the slim home/bank.nix instead.
  home-manager = {
    useUserPackages = true;
    useGlobalPkgs = true;
    backupFileExtension = "backup";
    extraSpecialArgs = { inherit (inputs) lazyvim; inherit hostName inputs; };
    users.anton.imports = [ ../../home/bank.nix ];
  };

  # Headless server tooling (the GUI packages.nix is desktop-only).
  environment.systemPackages = with pkgs; [
    docker-compose
    git
    btop
    smartmontools
    rsync
    tmux
    eza
    tldr
    pciutils
    claude-code
    # Discord health-alert notifier (smartd + ZED call it automatically; this
    # puts it on PATH so `sudo discord-alert …` can send a manual test).
    discord-alert
    # Bandwidth test (`librespeed-cli`). LibreSpeed rather than an Ookla client:
    # the speedtest.net clients are either unfree (ookla-speedtest) or scrape an
    # API their own ToS forbids, which is what got the FOSS ones mothballed.
    librespeed-cli
    # sqlite3 CLI with readline (the plain `sqlite` package's binary has no line
    # editing/history) — for poking at app databases like Jellyfin's.
    sqlite-interactive
    # Music downloaders — run here rather than a desktop so output lands
    # straight in /mnt/vault/data/media without the NFS all_squash write dance,
    # and the YouTube-Premium cookie file stays local to the box. yt-dlp for
    # grabs/format inspection; spotdl wraps it for Spotify-sourced tags + cover
    # art. Both shell out to ffmpeg, which the desktops get from packages.nix
    # but this headless host otherwise lacks.
    yt-dlp
    spotdl
    ffmpeg
    # Terminfo for kitty, so SSHing in from a kitty terminal (TERM=xterm-kitty)
    # doesn't break pagers/line-editing. This box has no GUI/kitty itself; it's
    # just the terminfo entry the remote side needs.
    kitty.terminfo
  ];
}
