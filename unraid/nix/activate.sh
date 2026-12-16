#!/bin/bash
# Restores the RAM-side pieces of the Nix + Home Manager setup on Unraid.
#
# The store, profiles and this script live on a ZFS dataset mounted at /nix and
# persist. /etc and /root are rebuilt from /boot at every boot, so the links into
# /nix are recreated here. Unraid runs this at array start through a
# disks_mounted event hook, which /boot/config/go installs (see scripts/patch-go.sh).
# Safe to re-run any time.
[ -d /nix/unraid ] || exit 0

mkdir -p /etc/nix
ln -sfn /nix/unraid/nix.conf /etc/nix/nix.conf

ln -sfn /nix/var/nix/profiles/per-user/root/profile /root/.nix-profile

# Persistent clone of this repo, so ~/dotfiles survives reboots. Never replaces a
# real ~/dotfiles directory (e.g. a temporary clone).
if [ -d /nix/unraid/dotfiles/.git ] && { [ ! -e /root/dotfiles ] || [ -L /root/dotfiles ]; }; then
  ln -sfn /nix/unraid/dotfiles /root/dotfiles
fi

cat > /etc/profile.d/nix.sh <<'EOS'
# Nix (single-user, root) + Home Manager. Managed by dotfiles/unraid.
if [ -e /root/.nix-profile/etc/profile.d/nix.sh ]; then
  . /root/.nix-profile/etc/profile.d/nix.sh
fi
if [ -e /root/.nix-profile/etc/profile.d/hm-session-vars.sh ]; then
  . /root/.nix-profile/etc/profile.d/hm-session-vars.sh
fi
if [ -e /root/.config/unraid/shellrc ]; then
  . /root/.config/unraid/shellrc
fi
EOS
chmod 755 /etc/profile.d/nix.sh

# --- radeontop (replaces the radeontop plugin) -------------------------------
# The plugin loaded amdgpu, opened up /dev/dri for containers, and put radeontop
# in /usr/bin. gpustat runs `radeontop` from the WebGUI's PHP, whose PATH doesn't
# include the Nix profile, so link it into /usr/bin. Never overwrite a real file
# (the plugin's binary while it's still installed).
modprobe amdgpu 2>/dev/null
chmod -R 777 /dev/dri 2>/dev/null
nix_radeontop=/root/.nix-profile/bin/radeontop
if [ -x "$nix_radeontop" ] && { [ ! -e /usr/bin/radeontop ] || [ -L /usr/bin/radeontop ]; }; then
  ln -sfn "$nix_radeontop" /usr/bin/radeontop
fi

# Re-link the current Home Manager generation's files into /root.
hm=/nix/var/nix/profiles/per-user/root/home-manager
if [ -x "$hm/activate" ]; then
  if ! (export HOME=/root USER=root; . /etc/profile.d/nix.sh; "$hm/activate") >/tmp/nix-unraid-hm.log 2>&1; then
    logger -t nix-unraid "Home Manager activation failed, see /tmp/nix-unraid-hm.log"
  fi
fi

logger -t nix-unraid "Nix environment activated"

# WebZFS (replaces the ZFS Master plugin). Backgrounded: emhttp waits for this hook.
[ -x /nix/unraid/webzfs.sh ] && (/nix/unraid/webzfs.sh start >/dev/null 2>&1 &)
