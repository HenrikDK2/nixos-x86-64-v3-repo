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
      directories = lib.filterAttrs
        (name: type: type == "directory" && builtins.pathExists (./pkgs + "/${name}/default.nix"))
        (builtins.readDir ./pkgs);

      recipesFor = final: lib.mapAttrs (name: _:
        let
          recipe = import (./pkgs + "/${name}");
          validate = { package, buildTarget ? lib.id, cache ? true }:
            assert lib.assertMsg (builtins.isBool cache) "pkgs/${name}: cache must be a boolean";
            assert lib.assertMsg (lib.isFunction buildTarget) "pkgs/${name}: buildTarget must be a function";
            { inherit package buildTarget cache; };
          checked = lib.mirrorFunctionArgs recipe (args:
            builtins.addErrorContext "while reading the recipe in pkgs/${name}"
              (validate (recipe args)));
        in
        lib.callPackageWith (final // { inherit inputs tune; recipeName = name; }) checked {}
      ) directories;

      combinedOverlay = final: prev:
        cachyosOverlay final prev // lib.mapAttrs (_: recipe: recipe.package) (recipesFor final);

      recipes = recipesFor pkgs;
      targets = lib.mapAttrs (name: recipe: recipe.buildTarget pkgs.${name}) recipes;
    in
    {
      overlays.default = combinedOverlay;
      packages.${system} = targets;
      cachePackages.${system} = lib.filterAttrs (name: _: recipes.${name}.cache) targets;

      nixosModules.default = { options, ... }: {
        config = {
          nixpkgs.overlays = [ self.overlays.default ];

          nix.settings = {
            extra-substituters = [
              "https://nixos-x86-64-v3-repo.cachix.org"
            ];

            extra-trusted-public-keys = [
              "nixos-x86-64-v3-repo.cachix.org-1:5cNXpGpvFb1eY+WXd9Sm8wdBlU84lhyy8AWI5F1ySJs="
            ];
          };
        } // lib.optionalAttrs (options ? home-manager.sharedModules) {
          home-manager.sharedModules = [ inputs.lookapp.homeModules.default ];
        };
      };
    };
}
