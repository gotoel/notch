{
  description = "A notch at the top of the screen: music, weather, temperatures and batteries";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  # Only for `nix run .#media`: notchd itself does not need it.
  inputs.demoshot = {
    url = "github:gotoel/demoshot";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      self,
      nixpkgs,
      demoshot,
    }:
    let
      forAll =
        f: nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (s: f nixpkgs.legacyPackages.${s});
      # 0.1.0-unstable-YYYY-MM-DD.HHMM, by the date and time (UTC) of the commit it is built from:
      # a new version for every change, even several in a day, so updaters that compare versions
      # see it.
      date = self.lastModifiedDate or "19700101000000";
      part = start: length: builtins.substring start length date;
      version = "0.1.0-unstable-${part 0 4}-${part 4 2}-${part 6 2}.${part 8 4}";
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
      # nix run .#media: the README's GIFs, made again from this checkout (into ./docs).
      apps = forAll (pkgs: {
        media = {
          type = "app";
          program = nixpkgs.lib.getExe (
            pkgs.callPackage ./nix/media.nix {
              notchd = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
              demoshot = demoshot.packages.${pkgs.stdenv.hostPlatform.system}.default;
            }
          );
          meta.description = "Records the README's GIFs into docs/";
        };
      });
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
