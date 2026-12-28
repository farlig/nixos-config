# AGENTS.md

Vendor-neutral instructions for any LLM coding agent working in this repo.
This is the canonical agent guide — do **not** create a `CLAUDE.md` (or any
other provider-specific file) with real content; keep notes here. `CLAUDE.md`,
if present, is only a symlink to this file for tools that look for it (it's
gitignored and local-only).

## What this repo is

Anton's NixOS configuration, a Nix flake on `nixpkgs` unstable. Three hosts:

- **antonixos** — gaming desktop. Limine bootloader + secure boot, NVIDIA on
  the CachyOS kernel, Steam/gaming, 3440x1440@165 ultrawide (`DP-1`).
- **xps13** — laptop for schoolwork. systemd-boot, LUKS2 full disk encryption
  (root + swap, single passphrase), laptop power management (thermald,
  auto-cpufreq, powertop), bluetooth/upower, fwupd/LVFS firmware.
- **bank** — headless home server. systemd-boot, ZFS data pool `vault` + sanoid
  snapshots, Docker compose stacks, NFS server, Tailscale subnet router for the
  home LAN, key-only SSH. `docs/truenas-migration.md` is the runbook for standing
  the box up from scratch.

Desktop stack (antonixos + xps13 only): **niri** (Wayland compositor),
**noctalia** shell + greeter, **luciole** file manager, **stylix** theming
(catppuccin-mocha), kitty, yazi, neovim (LazyVim), zsh. home-manager is wired
in as a NixOS module for user `anton` on every host; bank gets a lean headless profile.

antonixos and bank are the machines this config is deployed to. xps13's host
files stay in the repo and must keep evaluating, but the laptop is not currently
running NixOS.

## Layout

The repo follows the **dendritic pattern** (github.com/mightyiam/dendritic):
`flake.nix` hands `./modules` to flake-parts via import-tree, and **every `.nix`
file under `modules/` is a flake-parts module**, loaded automatically. A file
is one feature. It adds its NixOS and/or home-manager config to a few named
lower-level modules ("aspects") under `flake.modules`:

| Aspect                         | Holds                                            | Used by |
|--------------------------------|--------------------------------------------------|---------|
| `nixos.base` / `homeManager.base`       | what every machine needs (`modules/base/`) | all hosts |
| `nixos.desktop` / `homeManager.desktop` | the graphical session (`modules/desktop/`) | antonixos, xps13 |
| `nixos.<host>` / `homeManager.<host>`   | one machine (`modules/hosts/<host>/`)      | that host |
| `homeManager.termfilechooser`           | the old yazi-in-kitty file chooser         | nobody (kept to switch back) |

`modules/flake/hosts.nix` builds each system from those aspects
(`antonixos = [ base desktop antonixos ]`, `bank = [ base bank ]`). The HM
aspects reach user `anton` through `home-manager.users.anton.imports`:
`modules/base/home-manager.nix` adds `homeManager.base`, `modules/desktop/bundle.nix`
adds `homeManager.desktop`, and each `host.nix` adds `homeManager.<host>`.
Nothing goes through `specialArgs`: a file that needs a flake input takes
`{ inputs, ... }` at the top level and closes over it in the lower-level
module. Per-host differences are expressed by *which aspect a file adds to*,
never by branching on a hostname.

```
.github/
  workflows/ci.yml            CI: the eval gate on push + a weekly flake-bump preview
  scripts/eval-hosts.sh       the eval loop both CI jobs run
flake.nix                     inputs + `mkFlake … (import-tree ./modules)`
flake.lock
docs/
  truenas-migration.md        install runbook for bank (partitioning, pool import, cutover)
modules/
  flake/
    parts.nix                 flake-parts setup: systems, the flake.modules option
    hosts.nix                 nixosConfigurations: which aspects make up each host
  base/                       nixos.base + homeManager.base (all hosts)
    nix.nix                   nix daemon settings, GC, allowUnfree, insecure pkgs
    caches.nix                ALL binary substituters/keys (single source of truth)
    locale.nix                timezone/locale (Europe/Copenhagen, en_DK), console keymap
    networking.nix            NetworkManager, tailscale
    boot.nix                  EFI vars only (bootloader is per-host)
    users.nix                 user `anton` (wheel/video/networkmanager, zsh login shell)
    state-version.nix         system.stateVersion + home.stateVersion
    home-manager.nix          HM as a NixOS module; homeManager.base identity
    nvim.nix  yazi.nix  comma.nix   HM: neovim+LazyVim, yazi, comma (nix-index-database)
  desktop/                    nixos.desktop + homeManager.desktop (antonixos, xps13)
    bundle.nix                external flake modules (chaotic, stylix, noctalia-greeter,
                              luciole) + hooks homeManager.desktop into HM
    niri.nix                  programs.niri, polkit-gnome agent, hardware.graphics default
    greeter.nix               noctalia greeter + the appearance-sync polkit rule
    boot-splash.nix           quiet/plymouth boot (desktop-only)
    luciole.nix               file manager: program, gvfs, FileChooser portal (system) +
                              folder/archive mime defaults, FileManager1 override (HM)
    termfilechooser.nix       homeManager.termfilechooser (unused) + how to switch back
    packages.nix              desktop packages (noctalia, helium, wrapped equibop, …)
                              + SUDO_ASKPASS
    audio.nix  fonts.nix  kdeconnect.nix  network-share.nix (bank's NFS exports)
    stylix.nix                system stylix + the HM per-app opt-outs
    flatpak.nix               services.flatpak + nix-flatpak HM module + update policy
    noctalia.nix  vicinae.nix  kitty.nix  zsh.nix  fastfetch.nix   HM programs
    xdg.nix                   lowercase xdg.userDirs, xdg.mimeApps URL-scheme handlers
  hosts/
    antonixos/                nixos.antonixos + homeManager.antonixos
      host.nix                hostname, limine+SB, cachyos kernel, xkb, bluetooth, nvidia
      config-antonixos.kdl    raw niri config (niri.nix links it into ~/.config)
      packages.nix  steam.nix  audio.nix (Maxwell mic boost)  nix-ld.nix
      udev.nix                QMK/VIA udev rules + a Wooting rule
      server-picker-x.nix     Server Picker X (via nix-ld); its `sudo iptables` goes
                              through a pkexec helper into its own chain ahead of nixos-fw
      epic-games-launcher.nix Epic's Linux .deb, run in a steam-run that shares /tmp
      eac/eac.nix             EAC Linux v2 boot (Fortnite): the `eac` specialisation,
                              its signed systemd-boot entry, eac-setup/-reboot/-status
      eac/_packages.nix       the CachyOS binaries + NVIDIA userspace at the matching version
      eac/kernel-config       CONFIG_ lines of that kernel (from its -headers package)
      bitwarden.nix  twintail.nix  sober.nix   HM: Bitwarden (nixpkgs) + Flathub apps
    xps13/                    nixos.xps13 + homeManager.xps13
      host.nix                hostname, systemd-boot, resume device, kernel, xkb, upower
      _hardware-configuration.nix  also holds the LUKS2 entries (cryptroot/cryptswap)
      power.nix               lid/suspend-then-hibernate, thermald, auto-cpufreq, powertop
      fprintd.nix  fwupd.nix  idle.nix (swayidle chain)
      bitwarden-flatpak.nix   polkit unlock action (system) + Flatpak, SSH agent,
                              Firefox native-messaging bridge (HM)
      config-xps13.kdl  niri.nix
    bank/                     nixos.bank + homeManager.bank
      host.nix                hostname/hostId, systemd-boot, journald cap
      zfs.nix  sanoid.nix  alerting.nix (discord-alert, smartd, ZED)  scrutiny.nix
      docker.nix  shoko-backup.nix  amp-backup.nix  nfs-server.nix  localadm.nix
      subnet-router.nix  ssh.nix  packages.nix
      zsh.nix                 HM: lean headless zsh (starship)
```

**Files that are not modules** live under a path containing `/_`, which
import-tree skips: each `_hardware-configuration.nix` (left as
nixos-generate-config writes it, imported by path from `host.nix`),
`callPackage` files (`_<name>.pkg.nix`) and `eac/_packages.nix`. Non-`.nix`
files (`.kdl`, `kernel-config`) can sit anywhere.

## Build & verify

- Rebuild (interactive): `sudo nixos-rebuild switch --flake ~/nixos-config#<host>`
  (zsh alias `update` targets `#$HOST`).
- **Deploy bank** from a desktop host (bank is headless): zsh alias `bupdate` =
  `nixos-rebuild switch --flake ~/nixos-config#bank --target-host anton@bank
  --elevate=sudo` — builds locally, copies over Tailscale, activates with
  remote sudo (bank's wheel sudo is passwordless, SSH is key-only).
- **Agent-run rebuild:** use `pkexec` so authentication goes through the GUI
  polkit agent (`polkit-gnome`, started from `modules/desktop/niri.nix`), whose
  dialog accepts either the password *or* a fingerprint,
  instead of blocking on a dead TTY:
  `setsid pkexec nixos-rebuild switch --flake ~/nixos-config#<host> < /dev/null`.
  The `setsid … < /dev/null` detaches from any controlling TTY so pkexec routes to
  the registered GUI agent rather than a text prompt; the `~` is expanded by the
  caller's shell, so pkexec gets an absolute flake path (it does not preserve cwd).
  Fingerprint auth needs `services.fprintd.enable` + an enrolled finger (xps13
  only). The old `sudo -A` + ksshaskpass path (`SUDO_ASKPASS` in
  `modules/desktop/packages.nix`) still works for other agent commands, but its
  dialog is password-only.
- **New files must be `git add`ed before they exist for Nix.** The flake only
  sees tracked files, and import-tree loads whatever is there, so an unstaged
  module is silently absent (and a deleted-but-staged one silently present).
- Eval-only check (no root, no build — use this to validate changes):
  `nix eval .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath`
- CI (`.github/workflows/ci.yml`) runs that same eval for all three hosts on
  every push. It builds nothing and needs no secrets, so it catches eval-level
  breakage only — renamed options, a bad flake bump, and xps13 drifting while it
  is undeployed. Eval is pinned by `flake.lock`, so a push run only re-checks
  what is committed.
- A second job, weekly and on demand, runs `nix flake update` in the runner and
  evaluates against that throwaway lock: it answers whether `flupdate` is safe
  before you run it. A failure there is upstream's, not the repo's.
- Parse a single file: `nix-instantiate --parse <file>.nix`.
- Hosts are `antonixos`, `xps13` and `bank`. `$HOST` on each machine matches
  its hostname.

## Where things live (quick index)

Pick the aspect first (every host → `base`, desktops → `desktop`, one machine →
`<host>`), then the file for that feature in the matching directory. A new
feature is a new file there. No import list to update.

- **A niri keybind / window-rule / startup app** → `modules/hosts/<host>/config-<host>.kdl`
  (raw KDL, hand-written — niri comes from nixpkgs' `programs.niri` module, which
  has no config settings API; this file is the whole config).
  The two KDL files are near-identical; keep them in sync when a change is generic.
- **A shell alias / prompt / env var for the login shell** → `modules/desktop/zsh.nix`
  (desktops) and/or `modules/hosts/bank/zsh.nix` (bank) — they are separate
  configs on purpose; add to both if the alias makes sense on a server.
- **A package for the desktop hosts** → `modules/desktop/packages.nix`
  (or `home.packages` in a `homeManager.desktop` module if it's user-scoped).
  This does NOT reach bank.
- **A package for one machine only** → `modules/hosts/<host>/packages.nix`, or the
  feature's own file if it brings more than a package.
- **A server concern** (ZFS/sanoid, NFS exports, Docker, subnet routing, sshd)
  → its file in `modules/hosts/bank/`.
- **Something every machine including bank needs** → `modules/base/`.
- **A binary cache / substituter** → `modules/base/caches.nix` (not flake.nix nixConfig;
  see the note in that file re: first-build bootstrapping on a fresh machine).
- **Theming** → `modules/desktop/stylix.nix`: system-wide stylix, plus the HM
  opt-outs for apps that theme themselves (currently kitty, noctalia, yazi and
  rofi — anything noctalia's theme templates write must opt out, or HM activation
  fails on the clobbered file at the next-but-one rebuild).
  noctalia applies its own Catppuccin theme + templates to btop/kitty/niri/neovim/
  obsidian/yazi (see `modules/desktop/noctalia.nix` `theme.templates`).
- **The file manager / file picker** → `modules/desktop/luciole.nix` (system and
  HM halves). The previous yazi-in-kitty termfilechooser setup is kept as the
  unused `homeManager.termfilechooser` aspect; `modules/desktop/termfilechooser.nix`
  explains the three swaps to go back (HM aspect, portal block, and the
  portal-restart line in each `config-<host>.kdl`).
- **A URL-scheme / default-app handler** (e.g. `discord://` → equibop) →
  `xdg.mimeApps.defaultApplications` in `modules/desktop/xdg.nix`.
- **A udev rule / peripheral access** → `modules/hosts/antonixos/udev.nix` (one file
  for every device on that host, not a file per rule).
- **An idle / lock / suspend timeout** → `modules/hosts/xps13/idle.nix`
  (`homeManager.xps13`); the desktop deliberately has no idle chain.
- **A Flatpak app** → its own `modules/hosts/<host>/<app>.nix` adding
  `services.flatpak.packages` to `homeManager.<host>`. Flatpak itself, the
  nix-flatpak HM module and the update policy come from `modules/desktop/flatpak.nix`.
- **A new host** → a `modules/hosts/<name>/` directory whose `host.nix` imports its
  `_hardware-configuration.nix` and adds `homeManager.<name>`, plus a line in
  `modules/flake/hosts.nix`.

## Host differences

antonixos is the gaming desktop, xps13 the schoolwork laptop, bank the headless
server — place "laptop-ish" things (battery, firmware, fingerprint) in
`modules/hosts/xps13/`, not in `modules/desktop/` or `modules/base/`.

| Concern     | antonixos                         | xps13                              | bank                             |
|-------------|-----------------------------------|------------------------------------|----------------------------------|
| Role        | gaming desktop                    | schoolwork laptop                  | headless home server             |
| Bootloader  | Limine + secure boot + Windows    | systemd-boot                       | systemd-boot                     |
| Kernel      | `linuxPackages_cachyos`           | `linuxPackages_latest`             | nixpkgs default (ZFS-compatible) |
| GPU / GUI   | NVIDIA (cachyos pkg, open module) | Intel (default)                    | none (no desktop aspect)         |
| xkb layout  | `eu`                              | `dk`                               | n/a                              |
| Disk encryption | none                          | LUKS2 (root + swap, one passphrase) | none                            |
| Power/peripherals | bluetooth                   | thermald, auto-cpufreq, powertop, bluetooth, upower | none            |
| Firmware    | none                              | fwupd/LVFS                         | none                             |
| Extras      | Steam, gamescope, protontricks, sbctl, nix-ld, QMK/Wooting udev, EAC boot + Epic launcher | fprintd fingerprint, Bitwarden via Flatpak, suspend-then-hibernate | ZFS+sanoid, Docker, NFS server, subnet router, sshd |

fwupd is laptop-only — never add it to antonixos. bank must NOT use the CachyOS
kernel: ZFS needs a kernel with a matching module, so its kernel stays unset
(nixpkgs default).

## Conventions

- For any nixpkgs package / NixOS / home-manager option question, use the
  `nixos` MCP server rather than guessing — training data lags nixpkgs. It's
  wired in `.mcp.json`; `mcp-nixos` is installed system-wide.
- Home directories are lowercase (`downloads`, `videos`, …) via `xdg.userDirs`
  in `modules/desktop/xdg.nix`.
- `system.stateVersion` and `home.stateVersion` (both in
  `modules/base/state-version.nix` are `26.05`. Don't bump casually.
- nixpkgs is unstable; `allowUnfree = true`. Insecure-package allowances go in
  `modules/base/nix.nix` `permittedInsecurePackages`.
- Don't commit `.bak` / `.backup` files (home-manager writes `*.backup` on
  clobber; they're byproducts, not config — both patterns are gitignored).
- **Comments describe the config as it is now, not how it got here.** Keep the
  ones that explain current behaviour, a persistent gotcha, or what an option or
  input is for. Drop the story of a change — what broke, what was tried first,
  why it was swapped, the issue link for a problem that is already handled. The
  diff is the record of what changed, and that rationale doesn't get relocated
  into the commit message either; if it's worth keeping it belongs in this file.
  A comment also shouldn't point at unmanaged state outside the repo (an
  imperatively installed app, a path in `$HOME`): describe what the option does,
  not who happens to use it.
- Commit messages are a subject line only (`area: what changed`, lowercase),
  no rationale body.
- Only commit or push when explicitly asked.

## Gotchas already discovered (don't re-derive these)

- **niri keyboard layout is pinned in the KDL** (`input.keyboard.xkb` in each
  `config-<host>.kdl`). With that block empty, niri follows systemd-localed,
  which since systemd 261 no longer reads `/etc/X11/xorg.conf.d/00-keyboard.conf`
  and silently drops the layout to US. Don't remove the xkb block; keep it and
  `services.xserver.xkb.layout` in the host's `host.nix` in agreement.

- **niri is nixpkgs' `programs.niri` module** — there is no niri flake input.
  That module is minimal, so `modules/desktop/` supplies what it leaves
  out:
  - **A polkit authentication agent** — the module ships none, so GUI auth
    prompts (Bitwarden's `com.bitwarden.Bitwarden.unlock` auth_self, any
    `pkexec` needing a prompt) would silently fail. `niri.nix` runs
    `polkit-gnome` as a `systemd.user.services` unit (`wantedBy = niri.service`).
    It's the GTK agent on purpose: stylix themes its dialog and it dodges the
    Qt/Kvantum render crash a KDE agent hits under this session.
  - **`hardware.graphics.enable`** — not set by the module. antonixos sets its
    own (NVIDIA); xps13 (Intel) relies on the `lib.mkDefault true` in `niri.nix`.
    Don't remove it or xps13 loses GPU accel.
  - **Portal FileChooser** — the module defines `xdg.portal.config.niri` itself
    (and sets FileChooser to gtk because `programs.niri.useNautilus = false`), so
    `luciole.nix` must `lib.mkForce` the niri FileChooser to `luciole` (gtk fallback).
    `wayland-session.nix` (pulled in by the module) already adds the gtk portal
    and enables dconf/polkit/gnome-keyring, so those aren't re-declared.
  Stylix has no niri target, so there is **no** `stylix.targets.niri` opt-out —
  niri is themed by noctalia's templates.

- **noctalia greeter sync** runs `pkexec noctalia-greeter-apply-appearance` on
  every wallpaper/colour change (auto_sync), and its action defaults to
  `auth_admin`. A polkit rule in `modules/desktop/greeter.nix` authorizes it
  without a prompt by matching the action id `org.noctalia.greeter.apply-appearance`
  for the active local wheel session. (noctalia's policy annotates `exec.path`
  with the real store path, so pkexec binds this action by id, not by the
  `org.freedesktop.policykit.exec` fallback.)
  `security.polkit.enablePkexecWrapper = true` is required because nixpkgs made
  the setuid pkexec wrapper opt-in.
- **fastfetch icons** in `modules/desktop/fastfetch.nix` are written as `\uXXXX`
  escapes, not raw Nerd Font glyphs — the glyphs live in the Private Use Area and
  get silently stripped on edit. The logo uses `type: "kitty-direct"` (plain
  `kitty` needs image libs nixpkgs' fastfetch lacks) and an absolute path (no `~`).
- **SSH agent** is Bitwarden, and the socket path is per-host. antonixos uses
  the nixpkgs build's `~/.bitwarden-ssh-agent.sock` (`modules/hosts/antonixos/bitwarden.nix`);
  xps13 uses the Flatpak's
  `~/.var/app/com.bitwarden.desktop/data/.bitwarden-ssh-agent.sock`, pinned via a
  `BITWARDEN_SSH_AUTH_SOCK` flatpak override (`modules/hosts/xps13/bitwarden-flatpak.nix`).
  Each file sets `SSH_AUTH_SOCK` + ssh `IdentityAgent` to its own socket. bank
  has no Bitwarden (it is reached *with* the agent, not running one).
- **Bitwarden is a Flatpak on xps13, the nixpkgs build on antonixos** — each
  is a file in its host's directory (`homeManager.xps13` / `homeManager.antonixos`),
  so never move Bitwarden into `modules/desktop/`. Why: the
  nixpkgs build cannot enable biometric unlock — `setKeyForUser` panics on a null
  `clientKeyPartB64` (upstream bitwarden/clients#15790) — while the Flatpak's
  fingerprint unlock (polkit + the gnome-keyring secret service) works.
  Consequences to respect:
  - **The polkit unlock action must be registered.** Biometric unlock — desktop
    *and* browser — authenticates via the polkit action
    `com.bitwarden.Bitwarden.unlock`. The Flatpak can't install a system polkit
    policy itself, and the nixpkgs `bitwarden-desktop` package that ships it is not
    installed on this host, so `modules/hosts/xps13/bitwarden-flatpak.nix` registers it via a
    `writeTextDir` package. Without it, unlock fails "Action
    com.bitwarden.Bitwarden.unlock is not registered".
  - **Never declare `~/.config/autostart/bitwarden.desktop` via home-manager.** It
    lands as a read-only /nix/store symlink; Bitwarden writes that exact path on
    launch (`addOpenAtLogin`) and the resulting EROFS throw happens *before* it
    registers its `messagingService` IPC listener — silently breaking the app menu
    (File collapses to just Quit, no Settings), the account switcher, and the
    SSH-agent handlers. Autostart Bitwarden from niri `spawn-at-startup` in
    `config-<host>.kdl` instead, and keep the app's own "start on login" off.
  - **Firefox extension biometric unlock is wired up by hand** in
    `bitwarden-flatpak.nix` (upstream supports it — IPC transport #14836, sandbox
    biometric fix #18625, ~2026.5 — but the Flatpak doesn't auto-write the browser
    manifest, and its `desktop_proxy` bridge lives inside the sandbox). Three
    parts: (1) the polkit action above; (2) a proxy wrapper (`writeShellScript`)
    that runs `flatpak run --command=/app/Bitwarden/desktop_proxy
    com.bitwarden.desktop`; (3) the native-messaging manifest
    `com.8bit.bitwarden.json` (extension id `{446900e4-71c2-419f-a6a7-df9c091e268b}`)
    pointing at that wrapper. **Manifest location matters**: this nixpkgs Firefox
    (`MOZ_LEGACY_PROFILES=1`) reads it from `~/.mozilla/native-messaging-hosts/`
    even though its profile is the XDG `~/.config/mozilla/firefox` —
    `~/.config/mozilla/native-messaging-hosts` does NOT work.
  - **Linux has no first-unlock-with-biometrics**: after each app start you unlock
    once with master password/PIN, then fingerprint works for the rest of the
    session. Bitwarden autostarts and stays running, so that's once per boot.
- **NFS shares** on the desktop hosts mount bank's exports at
  `/mnt/vault/{data,configs,localadm}` (`modules/desktop/network-share.nix`).
  They are `noauto`/automount over Tailscale — they only mount on access,
  address the server by its MagicDNS name `bank`, and require `tailscaled` up.
  The server side (exports, all_squash to uid/gid 3000) is in `modules/hosts/bank/nfs-server.nix` and `localadm.nix`.
- **home-manager options live in the same feature files as the NixOS ones.**
  A file sets `flake.modules.homeManager.<aspect>` next to (or instead of)
  `flake.modules.nixos.<aspect>`; there is no separate `home/` tree. Inside a
  lower-level module, `config` is the NixOS/HM config, so a file that needs the
  flake-parts `config` (e.g. `config.flake.modules.homeManager`) binds it in a
  top-level `let` first, as `host.nix` and `bundle.nix` do.
- **xps13 is LUKS2-encrypted** (root + swap). Both volumes share one
  passphrase: systemd stage-1 (the only initrd nixpkgs ships) retries it on the
  swap volume, so boot shows a single prompt. The initrd prompt uses the
  `dk-latin1` console keymap from `locale.nix`. The UUIDs in `boot.initrd.luks.devices` are the LUKS *container*
  UUIDs; the btrfs UUID in `fileSystems` is the volume inside cryptroot.
  Swap runs through `/dev/mapper/cryptswap` and is also the hibernation resume
  device (`boot.resumeDevice`). Argon2id makes each unlock take a few seconds —
  that's by design, not a hang. The other hosts are unencrypted.
- **URL-scheme handlers** live in `xdg.mimeApps.defaultApplications` in
  `modules/desktop/xdg.nix`. Enabling `xdg.mimeApps` makes `~/.config/mimeapps.list` a
  read-only store symlink, so an app cannot self-register a scheme at runtime
  (Electron's `setAsDefaultProtocolClient` silently no-ops). Every scheme the
  session should handle has to be listed there — including the ones an app would
  otherwise claim for itself on first launch (`discord://`, `claude-cli://`,
  grimoire's, …).
- **The EAC boot (`modules/hosts/antonixos/eac/`) only works with CachyOS's files
  untouched.** Easy Anti-Cheat Linux v2 accepts a boot only if the kernel, its
  modules and the boot manager carry the CachyOS EAC CA's signature *alone* and
  the boot was verified + measured into the TPM. Consequences:
  - The kernel can't be built or patched here; it is CachyOS's prebuilt package,
    unpacked as-is (`dontFixup`). `kernel.override` throws on `kernelPatches`.
    Only CachyOS-signed modules load (`module.sig_enforce=1`), so any
    out-of-tree module (v4l2loopback etc.) is absent in that boot.
  - Kernel, nvidia-open modules and NVIDIA userspace bump together; the userspace
    version must equal the nvidia-open package's `nvidia-utils=` dependency, which
    usually isn't a version nixpkgs has, hence `mkDriver` with own hashes. The
    steps are in the header of `eac/_packages.nix`.
  - Limine neither verifies nor measures, so the EAC boot goes through CachyOS's
    signed systemd-boot at `EFI/cachyos-eac/` via the "CachyOS EAC" firmware
    entry + BootNext (`eac-reboot`). `boot.loader.limine.extraInstallCommands`
    rewrites its one entry from the default generation's specialisation on every
    rebuild. Picking the specialisation in the Limine menu boots fine but fails EAC.
  - Never `sbctl sign` anything under `EFI/cachyos-eac/` or
    `<ESP>/<machine-id>/linux-cachyos-eac/` (a second signature fails EAC), and
    don't switch antonixos to lanzaboote/UKIs.
  - The CachyOS EAC CA is appended to the firmware `db` (one-time `eac-setup`,
    backups in `/var/lib/eac-setup`). Fortnite: use DirectX 12 rendering, not
    "Performance" mode, which can hang NVIDIA GPUs (Xid 109).
- **vicinae's calculator must use the Qalculate backend.** Its default backend,
  numen, passes `QLocale::system().name()` into `std::locale`. Qt's locale name
  carries no codeset (`en_DK`), glibc only has `en_DK.UTF-8`, and the bare name
  can't be generated — `i18n.supportedLocales` normalizes everything to
  `.utf8`. So `std::locale` throws, every calculation errors out, and the
  launcher shows no result row at all. `modules/desktop/vicinae.nix` pins
  `settings.providers.calculator.preferences.backend = "qalculate"`. It has to
  be declarative: `programs.vicinae.settings` makes
  `~/.config/vicinae/settings.json` a read-only store symlink, so *any* change
  made in vicinae's own settings GUI fails to persist.
