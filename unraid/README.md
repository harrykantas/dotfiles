# Unraid: Nix + Home Manager

Proper package management for root on the Unraid box, without replacing Unraid.
Unraid's root filesystem is rebuilt from `/boot` at every boot, so everything
lives on a ZFS dataset mounted at `/nix`, and a boot hook re-links it.

```
flake.nix            Home Manager for root (nixpkgs 26.11)
home.nix             packages, ~/.vimrc, ~/.tmux.conf, env vars, shell aliases
files/               vimrc, tmux.conf
nix/nix.conf         -> /nix/unraid/nix.conf   (linked to /etc/nix/nix.conf)
nix/activate.sh      -> /nix/unraid/activate.sh (run at every array start)
scripts/install-nix.sh   dataset + single-user Nix install (pinned, checksummed)
scripts/patch-go.sh      adds the boot hook to /boot/config/go
setup.sh             first run, before make exists
```

## First time

```bash
git clone https://git.kant.as/harry/dotfiles.git && cd dotfiles/unraid
./setup.sh        # = make install: nix + home + go
```

Unraid has no `make`, so `setup.sh` installs Nix and borrows GNU make from
nixpkgs. After that, `make` is installed and `make -C unraid <target>`
(or `make unraid-<target>` from the repo root) works.

`make go` shows a diff of `/boot/config/go` and keeps a timestamped backup. It:
- adds a managed block that hooks `activate.sh` into Unraid's `disks_mounted` event
- comments out the old tmux/vimrc symlink lines and the `docker exec` kubectl alias,
  which Home Manager now covers

## Day to day

```bash
make home         # after editing home.nix or files/
make update       # bump nixpkgs + home-manager, then apply
make gc           # drop generations older than 30 days
nix shell nixpkgs#foo   # try something once
```

New files must be `git add`-ed before Nix can see them (flakes only read tracked
files). `make home` does `git add -N` for you.

## How boot works

1. `go` runs early and writes the hook `/usr/local/emhttp/plugins/nix-unraid/event/disks_mounted`.
   `/nix` doesn't exist yet at that point.
2. The array starts and the pools import. Unraid imports with `-N` and mounts only
   datasets under `/mnt`, so `/nix` is still not mounted. Then Unraid fires `disks_mounted`.
3. The hook runs `zfs mount zscratch/nix` if needed (`NIX_DATASET` when running `make go`),
   then `/nix/unraid/activate.sh`, which links `/etc/nix/nix.conf` and `~/.nix-profile`, writes
   `/etc/profile.d/nix.sh` (PATH, Home Manager session vars, `~/.config/unraid/shellrc`),
   and re-runs the current Home Manager generation's activation.

Log: `grep nix-unraid /var/log/syslog`, Home Manager output in `/tmp/nix-unraid-hm.log`.

## Limits

- **Single-user, no daemon.** Multi-user Nix needs systemd, which Unraid doesn't have.
- **`sandbox = false`** — Unraid's root is an initramfs and the sandbox's `pivot_root`
  fails there. Fine for substituted packages; source builds run unsandboxed.
- **No `nixbld` users** — `/etc/passwd` is rebuilt at boot, so builds run as root.
- **No system services.** Nothing here manages Docker, Samba, ZFS or Tailscale.
  Keep `zfs`, `docker`, `tailscale` and `smartctl` on Unraid's versions so they match
  the running kernel and daemons.
- **Stopping the array** from the WebGUI hangs while a process started from `/nix`
  is still running (e.g. a tmux session). Reboot and shutdown are fine.
- Unraid's own `~/.bash_profile` and `~/.bashrc` are left alone. Home Manager adds
  to the shell through `/etc/profile.d/nix.sh` instead.

## Removing it

Delete the managed block from `/boot/config/go` (and un-comment the old lines),
then `zfs destroy -r zscratch/nix` and reboot.
