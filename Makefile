SHELL := /bin/bash
BREW  := /opt/homebrew/bin/brew

export BREW
export HOMEBREW_NO_AUTO_UPDATE := 1
export HOMEBREW_NO_ANALYTICS   := 1
export HOMEBREW_NO_ENV_HINTS   := 1

.DEFAULT_GOAL := help
.PHONY: help install brew brew-upgrade brew-prune brew-trust brew-dump \
        dotfiles dotfiles-dry unstow touchid unraid

help:
	@echo "Setup"
	@echo "  make install        brew-trust + brew + dotfiles + touchid"
	@echo
	@echo "Packages"
	@echo "  make brew           install missing packages only (no upgrades, no reinstalls)"
	@echo "  make brew-upgrade   install missing + upgrade outdated"
	@echo "  make brew-prune     uninstall anything not in the Brewfile (asks first)"
	@echo "  make brew-trust     trust casks from non-brew taps"
	@echo "  make brew-dump      regenerate Brewfile from what is installed now"
	@echo
	@echo "Dotfiles"
	@echo "  make dotfiles       symlink home/ into ~"
	@echo "  make dotfiles-dry   show what dotfiles would do"
	@echo "  make unstow         remove the symlinks"
	@echo
	@echo "Unraid (Nix + Home Manager, see unraid/README.md)"
	@echo "  make unraid         same as unraid/setup.sh: nix + home + go"
	@echo "  make unraid-<t>     run target <t> in unraid/ (make unraid-help lists them)"

install: brew-trust brew dotfiles touchid
	@echo "==> Done."

# --- packages ---------------------------------------------------------------

# --no-upgrade: leave already-installed packages exactly as they are.
brew:
	@echo "==> Installing missing packages"
	@$(BREW) bundle install --no-upgrade --file=Brewfile

brew-upgrade:
	@echo "==> Installing missing packages and upgrading outdated"
	@$(BREW) update
	@$(BREW) bundle install --upgrade --file=Brewfile
	@$(BREW) upgrade

brew-prune:
	@./scripts/brew-prune.sh

brew-trust:
	@echo "==> Trusting non-Apple taps"
	@./scripts/brew-trust.sh

brew-dump:
	@$(BREW) bundle dump --force --describe --file=Brewfile.dump
	@echo "==> Wrote Brewfile.dump — diff it against Brewfile before replacing."

# --- dotfiles ---------------------------------------------------------------

# --no-folding symlinks leaf files instead of whole directories, so ~/.config
# and ~/.claude keep their unmanaged contents (e.g. ghostty/themes).
dotfiles:
	@command -v stow >/dev/null || { echo "error: stow missing — run 'make brew' first" >&2; exit 1; }
	@echo "==> Stowing home into $$HOME"
	@stow --no-folding --target="$$HOME" --restow home --adopt

dotfiles-dry:
	@command -v stow >/dev/null || { echo "error: stow missing — run 'make brew' first" >&2; exit 1; }
	@stow --no-folding --target="$$HOME" --restow --simulate --verbose=2 home --adopt

unstow:
	@stow --no-folding --target="$$HOME" --delete home

# --- system -----------------------------------------------------------------

touchid:
	@echo "==> TouchID for sudo"
	@./scripts/touchid-sudo.sh

# --- unraid -----------------------------------------------------------------

# Linux-only, run on the Unraid box. A fresh Unraid has no make, so the very
# first run is unraid/setup.sh; these work once Home Manager has installed make.
unraid:
	@$(MAKE) --no-print-directory -C unraid install

unraid-%:
	@$(MAKE) --no-print-directory -C unraid $*
