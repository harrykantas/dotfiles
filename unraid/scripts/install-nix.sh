#!/bin/bash
# Installs single-user Nix for root on Unraid, with the store on a ZFS dataset at /nix.
# Idempotent: creates the dataset only if it doesn't exist, installs Nix only if it's
# missing, and always refreshes /nix/unraid/{nix.conf,activate.sh,webzfs.sh}.
#
#   NIX_DATASET=zscratch/nix   dataset to create/use (default)
set -euo pipefail

NIX_VERSION=2.36.1
NIX_SHA256=f2e2db957cdd61d1553e1080e984044413cf46c714ce06ba2e2cc9b84297e678
DATASET=${NIX_DATASET:-zscratch/nix}
here=$(cd "$(dirname "$0")/.." && pwd)

die() { echo "error: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "run as root"
[ -f /etc/unraid-version ] || die "this is for Unraid"

# 1. Dataset at /nix. Its mountpoint is outside /mnt, so Unraid doesn't make it a share.
if ! mountpoint -q /nix; then
  if zfs list -H -o name "$DATASET" >/dev/null 2>&1; then
    [ "$(zfs get -H -o value mountpoint "$DATASET")" = /nix ] || die "$DATASET exists but isn't mounted at /nix"
    echo "==> Mounting $DATASET"
    zfs mount "$DATASET"
  else
    zpool list -H "${DATASET%%/*}" >/dev/null 2>&1 || die "pool ${DATASET%%/*} not found (set NIX_DATASET)"
    echo "==> Creating $DATASET at /nix"
    zfs create -o mountpoint=/nix -o compression=zstd -o atime=off "$DATASET"
  fi
fi

# 2. Persistent config + boot script, then link them (the installer needs nix.conf).
echo "==> Installing /nix/unraid/{nix.conf,activate.sh,webzfs.sh}"
install -D -m644 "$here/nix/nix.conf" /nix/unraid/nix.conf
install -D -m755 "$here/nix/activate.sh" /nix/unraid/activate.sh
install -D -m755 "$here/nix/webzfs.sh" /nix/unraid/webzfs.sh
/nix/unraid/activate.sh

# 3. Nix itself.
if [ -x /nix/var/nix/profiles/per-user/root/profile/bin/nix ]; then
  echo "==> Nix already installed: $(/nix/var/nix/profiles/per-user/root/profile/bin/nix --version)"
  exit 0
fi
echo "==> Installing Nix $NIX_VERSION (single-user, no daemon)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
tarball="nix-$NIX_VERSION-x86_64-linux.tar.xz"
curl -fsSL -o "$tmp/$tarball" "https://releases.nixos.org/nix/nix-$NIX_VERSION/$tarball"
echo "$NIX_SHA256  $tmp/$tarball" | sha256sum -c --quiet -
tar -xJf "$tmp/$tarball" -C "$tmp"
# The script warns that root installs are unsupported; for single-user on a
# root-only appliance that's fine (nix.conf above handles the two real issues).
USER=root HOME=/root bash "$tmp/nix-$NIX_VERSION-x86_64-linux/install" \
  --no-daemon --yes --no-channel-add --no-modify-profile 2>&1 | grep -v 'installing Nix as root is not supported'
/nix/unraid/activate.sh
echo "==> $(/root/.nix-profile/bin/nix --version) installed"
