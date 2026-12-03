{ lib, inputs, tune, packageDir }:
pkgs:

let
  directories = lib.filterAttrs
    (name: type: type == "directory" && builtins.pathExists (packageDir + "/${name}/default.nix"))
    (builtins.readDir packageDir);
in
lib.mapAttrs (name: _:
  let
    recipe = import (packageDir + "/${name}");
    validate = { package, buildTarget ? lib.id, cache ? true }:
      assert lib.assertMsg (builtins.isBool cache) "pkgs/${name}: cache must be a boolean";
      assert lib.assertMsg (lib.isFunction buildTarget) "pkgs/${name}: buildTarget must be a function";
      { inherit package buildTarget cache; };
    # callPackage inspects the argument names to inject dependencies. Expose
    # the original recipe signature through the validation wrapper.
    checked = lib.mirrorFunctionArgs recipe (args:
      builtins.addErrorContext "while reading the recipe in pkgs/${name}"
        (validate (recipe args)));
  in
  lib.callPackageWith (pkgs // { inherit inputs tune; recipeName = name; }) checked {}
) directories
