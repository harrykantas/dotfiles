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
nix/webzfs.sh        -> /nix/unraid/webzfs.sh   (WebZFS start/stop/status)
boot/nix-unraid.sh   -> /boot/config/nix-unraid.sh (sourced from go; installs the event hooks)
scripts/install-nix.sh   dataset + single-user Nix install (pinned, checksummed)
scripts/patch-go.sh      copies boot/nix-unraid.sh, adds the source line to go
setup.sh             first run, before make exists
```

## First time

```bash
git clone https://git.kant.as/harry/dotfiles.git && cd dotfiles/unraid
./setup.sh        # = make install: nix + home + go
# then keep a clone on /nix, so ~/dotfiles survives reboots:
git clone https://git.kant.as/harry/dotfiles.git /nix/unraid/dotfiles
```

At every boot `activate.sh` links `~/dotfiles` to `/nix/unraid/dotfiles` (unless
`~/dotfiles` is a real directory), so day to day it's just:

```bash
cd ~/dotfiles && git pull && make unraid-home
```

Unraid has no `make`, so `setup.sh` installs Nix and borrows GNU make from
nixpkgs. After that, `make` is installed and `make -C unraid <target>`
(or `make unraid-<target>` from the repo root) works.

`make go` keeps all of this out of `go` itself. It copies `boot/nix-unraid.sh` to
`/boot/config/nix-unraid.sh` and makes sure the last line of `go` is:

```bash
[ -f /boot/config/nix-unraid.sh ] && source /boot/config/nix-unraid.sh
```

It shows a diff of both files first and backs up `go` before changing it. It also
removes what older versions of this setup put in `go` (an inline `>>> nix-unraid`
block, and the tmux/vimrc/kubectl lines Home Manager now covers). `make go-dry`
shows the diff without writing. After editing `boot/nix-unraid.sh`, run `make go`
again.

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

1. `go` runs early and sources `/boot/config/nix-unraid.sh`, which writes the hook
   `/usr/local/emhttp/plugins/nix-unraid/event/disks_mounted`. `/nix` doesn't exist yet.
2. The array starts and the pools import. Unraid imports with `-N` and mounts only
   datasets under `/mnt`, so `/nix` is still not mounted. Then Unraid fires `disks_mounted`.
3. The hook runs `zfs mount zscratch/nix` if needed, then `/nix/unraid/activate.sh`, which:
   - links `/etc/nix/nix.conf`, `~/.nix-profile`, and `~/dotfiles` → `/nix/unraid/dotfiles`
   - writes `/etc/profile.d/nix.sh` (PATH, Home Manager session vars, `~/.config/unraid/shellrc`)
   - does what the radeontop plugin did: loads `amdgpu`, opens up `/dev/dri`, and links
     `/usr/bin/radeontop` to the Nix binary for gpustat (only if that path is free or a link)
   - re-runs the current Home Manager generation's activation
   - starts WebZFS in the background
4. When the array stops, the `stopping` hook stops WebZFS first, so nothing holds
   `/nix` open (a busy `/nix` makes the array stop hang).

## WebZFS

[WebZFS](https://github.com/webzfs/webzfs) replaces the ZFS Master plugin:
**http://unraid:26619**, log in as root with root's password. Plain HTTP on the
LAN, like the Unraid WebGUI itself.

- It runs as root and calls Unraid's own `zfs`/`zpool`/`zdb`/`smartctl`
  (`flake.nix` swaps those into the package), so it always matches the kernel module.
- Behind https://zfs.kant.as (router proxy, 10.0.0.1): `PROXY_IPS` in `webzfs.sh` lists the
  proxies whose forwarded headers are trusted, so redirects stay on https.
- Login uses Nix's PAM, which checks passwords via `/run/wrappers/bin/unix_chkpwd`
  (a NixOS path); `webzfs.sh start` creates that link.
- `/nix/unraid/webzfs.sh start|stop|restart|status`. State and the session key are in
  `/nix/unraid/webzfs/`, and the log is `/var/log/webzfs.log`.
- Without systemd, its scheduled tasks, System Services page and ZED buttons don't work.
  Leave snapshots and replication to BuddyBackup. WebZFS's sanoid pages would edit
  `/etc/sanoid`, which is in RAM and gone after a reboot.
- The `flash` pool is the boot device. Don't touch it from WebZFS.
- It can't destroy pools or datasets by design (use the CLI).
- After `make update`, run `/nix/unraid/webzfs.sh restart` to pick up a new version.

To run the hook by hand (e.g. if `nix` is missing in a shell):
`/usr/local/emhttp/plugins/nix-unraid/event/disks_mounted && source /etc/profile.d/nix.sh`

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

Delete the last two lines of `/boot/config/go` and `/boot/config/nix-unraid.sh`,
then `zfs destroy -r zscratch/nix` and reboot.
