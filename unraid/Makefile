SHELL := /bin/bash

# Nix isn't on make's PATH in a fresh shell (and not at all before `make nix`).
export PATH := /root/.nix-profile/bin:$(PATH)
NIX := nix
HM  := $(NIX) run .\#home-manager --

.DEFAULT_GOAL := help
.PHONY: help install nix home go go-dry update gc

help:
	@echo "Unraid: Nix + Home Manager for root"
	@echo
	@echo "Setup"
	@echo "  make install   nix + home + go"
	@echo "  make nix       create the /nix dataset (NIX_DATASET, default zscratch/nix), install Nix"
	@echo "  make home      apply home.nix (packages, vim/tmux config, env)"
	@echo "  make go        update /boot/config/go (shows diff, keeps a backup)"
	@echo "  make go-dry    show what 'make go' would change"
	@echo
	@echo "Day to day"
	@echo "  make update    bump nixpkgs/home-manager in flake.lock, then apply"
	@echo "  make gc        drop old generations (30d+) and collect garbage"

install: nix home go
	@echo "==> Done. Open a new shell (or: source /etc/profile.d/nix.sh)."

nix:
	@./scripts/install-nix.sh

# Untracked files are invisible to a flake inside a git repo.
home:
	@git add -N . 2>/dev/null || true
	@echo "==> Applying Home Manager config"
	@$(HM) switch --flake .#root -b hm-bak

go:
	@./scripts/patch-go.sh

go-dry:
	@./scripts/patch-go.sh --dry-run

update:
	@$(NIX) flake update
	@$(MAKE) --no-print-directory home

gc:
	@$(HM) expire-generations '-30 days'
	@$(NIX) profile wipe-history --older-than 30d
	@nix-collect-garbage
