{
  flake.modules.nixos.bank = { pkgs, ... }: {
    # Headless server tooling (the desktop packages are in modules/desktop).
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
      # art. Both shell out to ffmpeg, which the desktops get from their package set
      # but this headless host otherwise lacks.
      yt-dlp
      spotdl
      ffmpeg
      # Terminfo for kitty, so SSHing in from a kitty terminal (TERM=xterm-kitty)
      # doesn't break pagers/line-editing. This box has no GUI/kitty itself; it's
      # just the terminfo entry the remote side needs.
      kitty.terminfo
    ];
  };
}
