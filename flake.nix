{
  description = "Pantheon - Khonager's Personal Repository";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    teros-src = {
      url = "github:khonager/teros";
      flake = false;
    };
    tipstroke-stable = {
      url = "file+https://github.com/khonager/TipStroke/releases/download/linux-stable/tipstroke.json";
      flake = false;
    };
    tipstroke-unstable = {
      url = "file+https://github.com/khonager/TipStroke/releases/download/linux-unstable/tipstroke.json";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, teros-src, tipstroke-stable, tipstroke-unstable }:
    let
      system = "x86_64-linux";
      # Direct nix build/run opts into the licenses of TipStroke and Android SDK.
      # Overlay consumers set these options in their own nixpkgs configuration.
      pkgs = import nixpkgs {
        inherit system;
        config = { allowUnfree = true; android_sdk.accept_license = true; };
        overlays = [ self.overlays.default ];
      };
    in {
      overlays.default = final: prev: {
        teros = final.callPackage ./pkgs/teros { source = teros-src; };
        antigravity-shit-chat = final.callPackage ./pkgs/antigravity-shit-chat { };
        tipstroke = final.callPackage ./pkgs/tipstroke {
          manifests = { stable = tipstroke-stable; unstable = tipstroke-unstable; };
        };
        tipstroke-unstable = final.tipstroke.override { channel = "unstable"; };
      };
      packages.${system} = {
        inherit (pkgs) teros tipstroke tipstroke-unstable;
        default = pkgs.tipstroke;
      };
    };
}
