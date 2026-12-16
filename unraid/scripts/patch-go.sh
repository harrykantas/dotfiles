#!/bin/bash
# Installs boot/nix-unraid.sh to /boot/config and makes go source it (last line).
# Also removes what earlier versions of this script put in go: the inline
# ">>> nix-unraid" block and the lines it commented out (which Home Manager covers).
# Shows a diff first; writes a timestamped backup of go before changing it.
#
#   patch-go.sh --dry-run   show the diff only
#   patch-go.sh             show the diff and apply
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
GO=${GO_FILE:-/boot/config/go}
DEST=${BOOT_FILE:-/boot/config/nix-unraid.sh}
SRC=$here/boot/nix-unraid.sh

COMMENT='# Nix + Home Manager (managed by dotfiles/unraid)'
SOURCE_LINE="[ -f $DEST ] && source $DEST"

# Lines this setup replaced, in plain and commented-out form.
OLD_LINES=(
  'ln -sf /boot/config/dotfiles/tmux.conf /root/.tmux.conf'
  'ln -sf /boot/config/dotfiles/vimrc /root/.vimrc'
  "echo 'alias kubectl=\"docker exec -it k3d-unraid-k3s-server-0 kubectl\"' >> /root/.bash_profile"
)
OLD_TAG='# [nix-unraid: now in Home Manager] '
OLD_BEGIN='# >>> nix-unraid (managed by dotfiles/unraid, edit there) >>>'
OLD_END='# <<< nix-unraid <<<'

[ -f "$GO" ] || { echo "error: $GO not found" >&2; exit 1; }
new=$(mktemp)
trap 'rm -f "$new"' EXIT

drop=$(for l in "${OLD_LINES[@]}"; do printf '%s\n%s%s\n' "$l" "$OLD_TAG" "$l"; done
       printf '%s\n%s\n' "$COMMENT" "$SOURCE_LINE")
awk -v begin="$OLD_BEGIN" -v end="$OLD_END" -v drop="$drop" '
  BEGIN { n = split(drop, d, "\n"); for (i = 1; i <= n; i++) if (d[i] != "") skipline[d[i]] = 1 }
  $0 == begin { inblock = 1; next }
  inblock { if ($0 == end) inblock = 0; next }
  ($0 in skipline) { next }
  { print }
' "$GO" > "$new"

# Trim trailing blank lines, then append the source line.
sed -i -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$new"
printf '\n%s\n%s\n' "$COMMENT" "$SOURCE_LINE" >> "$new"

go_changed=1; diff -q "$GO" "$new" >/dev/null && go_changed=0
file_changed=1; cmp -s "$SRC" "$DEST" && file_changed=0

if [ $go_changed = 0 ] && [ $file_changed = 0 ]; then
  echo "==> $GO and $DEST are up to date"
  exit 0
fi
if [ $file_changed = 1 ]; then
  echo "==> $DEST:"
  if [ -f "$DEST" ]; then diff -u "$DEST" "$SRC" --label "$DEST" --label "$DEST (new)" || true
  else echo "    new file, from $SRC"; fi
fi
if [ $go_changed = 1 ]; then
  echo "==> $GO:"
  diff -u "$GO" "$new" --label "$GO" --label "$GO (new)" || true
fi

if [ "${1:-}" = --dry-run ]; then
  echo "==> Dry run, nothing written"
  exit 0
fi
if [ $file_changed = 1 ]; then
  install -m644 "$SRC" "$DEST"
  echo "==> Wrote $DEST"
fi
if [ $go_changed = 1 ]; then
  backup="$GO.bak-$(date +%Y%m%d-%H%M%S)"
  cp -p "$GO" "$backup"
  cat "$new" > "$GO"
  echo "==> Wrote $GO (backup: $backup)"
fi
