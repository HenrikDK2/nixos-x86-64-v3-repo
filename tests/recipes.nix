{ pkgs, tune, recipes, packages, cachePackages }:

let
  kernel = "linux-cachyos-latest-lto-x86_64-v3";
  cacheMatchesPackages = name: cachePackages.${name}.drvPath == packages.${name}.drvPath;
in
assert import ../lib/v3-check.nix { inherit (pkgs) lib; } recipes;
assert packages.${kernel}.drvPath == pkgs.${kernel}.kernel.drvPath;
assert packages ? proton-cachyos-x86_64-v3 && !(cachePackages ? proton-cachyos-x86_64-v3);
assert builtins.all cacheMatchesPackages (builtins.attrNames cachePackages);
tune { c = true; rust = true; } (pkgs.runCommand "check-recipe-flags" {
  NIX_CFLAGS_COMPILE = "-DRECIPE_TEST";
  env.RUSTFLAGS = "-C debuginfo=1";
} ''
  [[ "$NIX_CFLAGS_COMPILE" == *"-DRECIPE_TEST -march=x86-64-v3 -mtune=generic"* ]]
  [[ "$RUSTFLAGS" == "-C debuginfo=1 -C target-cpu=x86-64-v3" ]]
  touch "$out"
'')
