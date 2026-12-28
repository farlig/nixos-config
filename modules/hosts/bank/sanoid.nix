# Snapshots
# There is no replication target: snapshots are the only copies and they live
# on the same pool. Worth adding syncoid to an offsite pool.
#
# Heads up: sanoid ships a built-in `template_default` (hourly=48, daily=90,
# monthly=6). A dataset section only *overrides* the keys it names, so a
# bare `daily = N` silently inherits hourly=48 and monthly=6. Zero out the
# periods you don't want explicitly, as done below.
{
  flake.modules.nixos.bank = {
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
  };
}
