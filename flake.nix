{
  description = "A notch at the top of the screen: music, weather, temperatures and batteries";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      forAll =
        f: nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (s: f nixpkgs.legacyPackages.${s});
      # 0.1.0-unstable-YYYY-MM-DD, by the date of the commit it is built from: a new version for
      # every change, so updaters that compare versions see it.
      date = self.lastModifiedDate or "19700101000000";
      version = "0.1.0-unstable-${builtins.substring 0 4 date}-${builtins.substring 4 2 date}-${builtins.substring 6 2 date}";
      # The modules' default package, with that version: still built with the user's nixpkgs.
      withVersion =
        module:
        { lib, pkgs, ... }:
        {
          imports = [ module ];
          programs.notchd.package = lib.mkDefault (pkgs.callPackage ./nix/package.nix { inherit version; });
        };
    in
    {
      packages = forAll (pkgs: rec {
        notchd = pkgs.callPackage ./nix/package.nix { inherit version; };
        notch = notchd; # its name before 2026-12-15
        default = notchd;
      });
      overlays.default = final: _: rec {
        notchd = final.callPackage ./nix/package.nix { inherit version; };
        notch = notchd;
      };
      nixosModules.default = withVersion ./nix/nixos.nix;
      homeManagerModules.default = withVersion ./nix/home-manager.nix;
      formatter = forAll (pkgs: pkgs.nixfmt);
      checks = forAll (
        pkgs:
        import ./nix/checks.nix {
          inherit pkgs;
          notch = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
          src = ./.;
        }
      );
    };
}
