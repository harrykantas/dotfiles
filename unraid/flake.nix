{
  description = "Home Manager for root on the Unraid box";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # ZFS web UI (replaces the ZFS Master plugin); see nix/webzfs.sh.
    webzfs = {
      url = "github:webzfs/webzfs";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, home-manager, webzfs, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        # WebZFS signs sessions with python-jose; CVE-2026-120459 is an auth bypass
        # with an EMPTY key only, and nix/webzfs.sh refuses to start without a real one.
        config.permittedInsecurePackages = [ "python3.14-python-jose-3.5.0" ];
      };

      # Unraid's own ZFS tools, so WebZFS's userland always matches the running
      # kernel module (Nix's zfs could be a different release).
      unraidTools = pkgs.runCommand "unraid-zfs-tools" { } ''
        mkdir -p $out/bin
        for t in zfs zpool zdb zstream smartctl; do ln -s /usr/sbin/$t $out/bin/$t; done
      '';
      webzfsPkg = pkgs.callPackage "${webzfs}/ports/nix/package.nix" {
        zfs = unraidTools;
        smartmontools = unraidTools;
      };
    in
    {
      homeConfigurations.root = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [ ./home.nix ];
        extraSpecialArgs.webzfs = webzfsPkg;
      };

      # `nix run .#home-manager` works before the first switch puts it on PATH.
      packages.${system} = {
        home-manager = home-manager.packages.${system}.home-manager;
        webzfs = webzfsPkg;
      };
    };
}
