{
  description = "Packages compiled for x86-64-v3";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel";
    lookapp.url = "github:kunkka19xx/look";

    low-latency-layer = {
      url = "github:Korthos-Software/low_latency_layer";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, ... }@inputs:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ combinedOverlay ];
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
    in
    {
      overlays.default = combinedOverlay;
      packages.${system} = targets;
      cachePackages.${system} = lib.filterAttrs (name: _: recipes.${name}.cache) targets;

      checks.${system}.recipes = import ./tests/recipes.nix {
        inherit pkgs tune;
        packages = targets;
        cachePackages = self.cachePackages.${system};
      };

      nixosModules.default = import ./modules {
        overlay = self.overlays.default;
        lookappModule = inputs.lookapp.homeModules.default;
      };
    };
}
