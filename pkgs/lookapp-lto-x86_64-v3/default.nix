{ inputs, stdenv, tune, recipeName }:

let
  upstream = inputs.lookapp.packages.${stdenv.hostPlatform.system}.default;
in {
  package = tune {
    c = true;
    rust = true;
    optLevel = 3;
    cargoOptLevel = 3;
    cargoLto = "fat";
    cargoCodegenUnits = 1;
  } (upstream.overrideAttrs (_: { pname = recipeName; }));
}
