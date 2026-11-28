{
  description = "Ableton Live, the Push 3 Linux build, as a desktop app";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      pkgs = import nixpkgs {
        system = "x86_64-linux";
        config.allowUnfree = true;
        overlays = [ self.overlays.default ];
      };
    in
    {
      overlays.default = final: _: {
        ableton-live-12 = final.callPackage ./nix/package.nix { };
        ableton-live-11 = final.callPackage ./nix/package.nix { liveMajor = 11; };
      };

      packages.x86_64-linux = {
        inherit (pkgs) ableton-live-12 ableton-live-11;
        default = pkgs.ableton-live-12;
      };

      nixosModules.default = ./nix/module.nix;
    };
}
