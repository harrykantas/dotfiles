# Nix + Home Manager on Unraid. Managed by dotfiles/unraid (boot/nix-unraid.sh);
# `make go` copies it to /boot/config/nix-unraid.sh. Sourced from the end of go.
#
# go runs before the array starts, so /nix (ZFS dataset zscratch/nix) doesn't exist
# yet. Unraid imports pools with -N and mounts only datasets under /mnt, so this
# installs a disks_mounted event hook that mounts /nix itself and then runs
# /nix/unraid/activate.sh to restore the RAM-side links (and radeontop, /dev/dri).

mkdir -p /usr/local/emhttp/plugins/nix-unraid/event
cat > /usr/local/emhttp/plugins/nix-unraid/event/disks_mounted <<'HOOK'
#!/bin/bash
mountpoint -q /nix || zfs mount zscratch/nix 2>&1 | logger -t nix-unraid
[ -x /nix/unraid/activate.sh ] && /nix/unraid/activate.sh
HOOK
chmod 755 /usr/local/emhttp/plugins/nix-unraid/event/disks_mounted

# Stop long-running processes from /nix (WebZFS) before the array stops; a
# process holding /nix open makes the array stop hang.
cat > /usr/local/emhttp/plugins/nix-unraid/event/stopping <<'HOOK'
#!/bin/bash
[ -x /nix/unraid/webzfs.sh ] && /nix/unraid/webzfs.sh stop
HOOK
chmod 755 /usr/local/emhttp/plugins/nix-unraid/event/stopping
