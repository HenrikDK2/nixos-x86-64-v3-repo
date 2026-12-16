{
  description = "Packages compiled for x86-64-v3";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel";
    lookapp.url = "github:kunkka19xx/look";
    stilra = {
      url = "github:HenrikDK2/Stilra/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, ... }@inputs:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ combinedOverlay ];
        # Stilra is unfree (PolyForm Noncommercial); matches the dotfiles.
        config.allowUnfree = true;
      };

      cachyosOverlay = inputs.nix-cachyos-kernel.overlays.pinned;

      inherit (nixpkgs) lib;
      tune = import ./lib/tune.nix { inherit lib; };
      recipesFor = import ./lib/recipes.nix {
        inherit lib inputs tune;
        packageDir = ./pkgs;
      };

      combinedOverlay = final: prev:
        cachyosOverlay final prev // lib.mapAttrs (_: recipe: recipe.package) (recipesFor final);

      recipes = recipesFor pkgs;
      targets = lib.mapAttrs (name: recipe: recipe.buildTarget pkgs.${name}) recipes;
      redistributable = import ./lib/licenses.nix { inherit lib; };
    in
    {
      overlays.default = combinedOverlay;
      packages.${system} = targets;
      cachePackages.${system} = lib.filterAttrs (name: _: recipes.${name}.cache) targets;

      # Checked before each push: only redistributable builds go to Cachix.
      cacheLicenses.${system} = lib.mapAttrs
        (name: target: redistributable { package = pkgs.${name}; inherit target; })
        self.cachePackages.${system};

      releaseUpdates.${system} = lib.mapAttrs (_: recipe: recipe.update)
        (lib.filterAttrs (_: recipe: recipe.update != null) recipes);

      devShells.${system}.release-updater = pkgs.mkShellNoCC {
        packages = [ (pkgs.python3.withPackages (ps: [
          ps.tree-sitter
          ps.tree-sitter-grammars.tree-sitter-nix
        ])) ];
      };

      checks.${system} = {
        recipes = import ./tests/recipes.nix {
          inherit pkgs tune recipes;
          packages = targets;
          cachePackages = self.cachePackages.${system};
        };

        kernel-layout = import ./tests/kernel-layout.nix {
          inherit pkgs;
          kernel = targets.linux-cachyos-latest-lto-x86_64-v3;
        };

        proton-release = targets.proton-cachyos-x86_64-v3;
      };

      nixosModules.default = import ./modules {
        overlay = self.overlays.default;
        lookappModule = inputs.lookapp.homeModules.default;
      };
    };
}
