# Root's environment on Unraid. Packages here replace xpkg/Slackware packages for
# interactive use: ~/.nix-profile/bin comes first in PATH (see nix/activate.sh).
#
# Leave kernel-facing tools on Unraid's own versions: zfs, docker, tailscale, smartctl.
{ pkgs, webzfs, ... }:
{
  home.username = "root";
  home.homeDirectory = "/root";
  home.stateVersion = "26.11"; # never change after the first switch

  programs.home-manager.enable = true;

  home.packages = with pkgs; [
    gnumake # Unraid ships without make; needed for this repo's Makefile
    vim
    tmux
    btop
    fastfetch # neofetch's maintained successor
    kubectl
    k9s
    ripgrep
    fd
    jq
    yq-go
    ncdu
    amdgpu_top
    radeontop # replaces ich777's radeontop plugin; gpustat needs it (see nix/activate.sh)
    webzfs # ZFS web UI on :26619, replaces the ZFS Master plugin (run by nix/webzfs.sh)
  ];
  # nixpkgs' vim ships bin/vi too, and ~/.nix-profile/bin is ahead of /usr/bin,
  # so `vi` is vim for every caller (git, crontab -e, ...), not Unraid's elvis.

  # Nix's pam_unix (used by WebZFS's login) checks passwords through the NixOS
  # helper path /run/wrappers/bin/unix_chkpwd; nix/webzfs.sh links it to this.
  home.file.".local/share/webzfs/unix_chkpwd".source = "${pkgs.linux-pam}/bin/unix_chkpwd";

  home.file.".vimrc".source = ./files/vimrc;
  home.file.".tmux.conf".source = ./files/tmux.conf;

  home.sessionVariables = {
    EDITOR = "vim";
    VISUAL = "vim";
    # k3d's load balancer publishes 6443 on the host, so a real kubectl/k9s works.
    KUBECONFIG = "/mnt/zcache/appdata/unraid-kubernetes/kubeconfig/unraid-k3s.yaml";
  };

  # Sourced from /etc/profile.d/nix.sh. Unraid generates ~/.bash_profile and
  # ~/.bashrc itself, so Home Manager doesn't own them.
  home.file.".config/unraid/shellrc".text = ''
    alias top=btop
  '';
}
