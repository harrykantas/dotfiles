#!/bin/bash
# First-time setup on a fresh Unraid: Unraid ships without make, so install Nix
# first and borrow GNU make from nixpkgs for the rest. After this, `make` is on
# PATH (home.nix installs gnumake) and the Makefile targets work directly.
#
#   ./setup.sh            same as `make install`
#   ./setup.sh <target>   any Makefile target
set -euo pipefail
cd "$(dirname "$0")"
./scripts/install-nix.sh
exec /root/.nix-profile/bin/nix shell nixpkgs#gnumake --command make "${@:-install}"
