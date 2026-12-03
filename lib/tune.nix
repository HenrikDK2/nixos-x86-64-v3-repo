{ lib }:

# Apply compiler settings after constructing or overriding the base package.
{ c ? false, rust ? false, optLevel ? null, extraCFlags ? [],
  cargoOptLevel ? null, cargoLto ? null, cargoCodegenUnits ? null, cmakeIpo ? false }:
package:
package.overrideAttrs (old:
  let
    env = old.env or {};
    nativeFlags = lib.optional (optLevel != null) "-O${toString optLevel}"
      ++ [ "-march=x86-64-v3" "-mtune=generic" ] ++ extraCFlags;
    rustFlags = [ "-C target-cpu=x86-64-v3" ]
      ++ lib.optional (optLevel != null && cargoOptLevel == null) "-C opt-level=${toString optLevel}";
    append = name: flags:
      lib.concatStringsSep " " (lib.filter (s: s != "") (
        [ (toString (env.${name} or (old.${name} or ""))) ] ++ flags
      ));
    settings = lib.optionalAttrs c {
      NIX_CFLAGS_COMPILE = append "NIX_CFLAGS_COMPILE" nativeFlags;
      NIX_CXXFLAGS_COMPILE = append "NIX_CXXFLAGS_COMPILE" nativeFlags;
    } // lib.optionalAttrs rust {
      RUSTFLAGS = append "RUSTFLAGS" rustFlags;
    } // lib.optionalAttrs (cargoOptLevel != null) {
      CARGO_PROFILE_RELEASE_OPT_LEVEL = toString cargoOptLevel;
    } // lib.optionalAttrs (cargoLto != null) {
      CARGO_PROFILE_RELEASE_LTO = cargoLto;
    } // lib.optionalAttrs (cargoCodegenUnits != null) {
      CARGO_PROFILE_RELEASE_CODEGEN_UNITS = toString cargoCodegenUnits;
    };
    # mkDerivation rejects a variable defined both at top level and in env.
    atTop = lib.filterAttrs (name: _: builtins.hasAttr name old) settings;
  in atTop // {
    env = env // builtins.removeAttrs settings (builtins.attrNames atTop);
  } // lib.optionalAttrs cmakeIpo {
    cmakeFlags = (old.cmakeFlags or []) ++ [ "-DCMAKE_INTERPROCEDURAL_OPTIMIZATION=ON" ];
  })
