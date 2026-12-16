#!/bin/bash
# Updates /boot/config/go for the Nix setup:
#   - adds (or refreshes) a managed block that installs the disks_mounted hook
#   - comments out lines Home Manager now covers (tmux/vim symlinks, kubectl alias)
# Shows a diff first. Writes a timestamped backup next to go before changing it.
#
#   patch-go.sh --dry-run   show the diff only
#   patch-go.sh             show the diff and apply
set -euo pipefail

GO=${GO_FILE:-/boot/config/go}
DATASET=${NIX_DATASET:-zscratch/nix}
BEGIN='# >>> nix-unraid (managed by dotfiles/unraid, edit there) >>>'
END='# <<< nix-unraid <<<'
TAG='# [nix-unraid: now in Home Manager] '

# Exact lines that Home Manager replaces.
SUPERSEDED=(
  'ln -sf /boot/config/dotfiles/tmux.conf /root/.tmux.conf'
  'ln -sf /boot/config/dotfiles/vimrc /root/.vimrc'
  "echo 'alias kubectl=\"docker exec -it k3d-unraid-k3s-server-0 kubectl\"' >> /root/.bash_profile"
)

[ -f "$GO" ] || { echo "error: $GO not found" >&2; exit 1; }
new=$(mktemp)
trap 'rm -f "$new"' EXIT

awk -v begin="$BEGIN" -v end="$END" -v tag="$TAG" -v sup="$(printf '%s\n' "${SUPERSEDED[@]}")" '
  BEGIN { n = split(sup, s, "\n"); for (i = 1; i <= n; i++) if (s[i] != "") drop[s[i]] = 1 }
  $0 == begin { skip = 1; next }
  skip && $0 == end { skip = 0; next }
  skip { next }
  ($0 in drop) { print tag $0; next }
  { print }
' "$GO" > "$new"

# Trim trailing blank lines, then append the managed block.
sed -i -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$new"
cat >> "$new" <<EOF

$BEGIN
# Nix store/profiles live on ZFS at /nix ($DATASET), which only exists after the
# pools import. Unraid imports with -N and mounts only datasets under /mnt, so the
# disks_mounted hook mounts /nix itself, then restores the RAM-side links.
mkdir -p /usr/local/emhttp/plugins/nix-unraid/event
cat > /usr/local/emhttp/plugins/nix-unraid/event/disks_mounted <<'HOOK'
#!/bin/bash
mountpoint -q /nix || zfs mount $DATASET 2>&1 | logger -t nix-unraid
[ -x /nix/unraid/activate.sh ] && /nix/unraid/activate.sh
HOOK
chmod 755 /usr/local/emhttp/plugins/nix-unraid/event/disks_mounted
$END
EOF

if diff -q "$GO" "$new" >/dev/null; then
  echo "==> $GO is already up to date"
  exit 0
fi
echo "==> Changes to $GO:"
diff -u "$GO" "$new" --label "$GO" --label "$GO (new)" || true

if [ "${1:-}" = --dry-run ]; then
  echo "==> Dry run, nothing written"
  exit 0
fi
backup="$GO.bak-$(date +%Y%m%d-%H%M%S)"
cp -p "$GO" "$backup"
cat "$new" > "$GO"
echo "==> Wrote $GO (backup: $backup)"
