{ overlay, lookappModule }:
{ lib, options, ... }:

{
  config = {
    nixpkgs.overlays = [ overlay ];

    nix.settings = {
      extra-substituters = [
        "https://nixos-x86-64-v3-repo.cachix.org"
      ];

      extra-trusted-public-keys = [
        "nixos-x86-64-v3-repo.cachix.org-1:5cNXpGpvFb1eY+WXd9Sm8wdBlU84lhyy8AWI5F1ySJs="
      ];
    };
  } // lib.optionalAttrs (options ? home-manager.sharedModules) {
    home-manager.sharedModules = [ lookappModule ];
  };
}
