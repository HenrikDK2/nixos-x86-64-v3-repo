{ lib }:

# Eval-time guard: every compiled derivation of every recipe carries the v3
# flags, unless the recipe declares `upstreamV3 = "reason"` (an upstream build
# that is already x86-64-v3). A new untuned recipe fails `nix flake check`.
let
  flags = import ./flags.nix;
  has = needle: drv: name:
    lib.hasInfix needle (toString (drv.env.${name} or drv.${name} or ""));
  carriesRust = drv: has flags.rust drv "RUSTFLAGS";
  carriesC = drv: lib.all (flag: has flag drv "NIX_CFLAGS_COMPILE") flags.c;
  # A Cargo build (RUSTFLAGS set) must carry both: its build scripts compile C
  # through the cc crate. Other builds must carry the C flags.
  carriesV3 = drv:
    if drv ? RUSTFLAGS || (drv.env or {}) ? RUSTFLAGS
    then carriesRust drv && carriesC drv
    else carriesC drv;
  # Component sets (Stilra) expose each compiled derivation and its Cargo
  # dependency layer through passthru; a plain package is checked itself.
  compiled = package:
    if lib.isDerivation package then
      if package ? passthru.unstamped
      then [ package.passthru.unstamped package.passthru.cargoArtifacts ]
      else [ package ]
    else
      lib.unique (lib.concatMap compiled
        (lib.filter (v: lib.isDerivation v && v ? passthru.unstamped) (lib.attrValues package)));
  problems = recipes: lib.concatLists (lib.mapAttrsToList (name: recipe:
    if recipe.upstreamV3 != null then []
    else
      let targets = compiled recipe.package; in
      if targets == [] then [ "${name}: no compiled derivation found to check" ]
      else map (drv: "${name}: ${drv.name or "derivation"} lacks the x86-64-v3 flags")
        (lib.filter (drv: !carriesV3 drv) targets)
  ) recipes);
in
recipes:
let found = problems recipes; in
assert lib.assertMsg (found == [])
  ("untuned recipes (tune them or declare upstreamV3 = \"reason\"):\n  "
    + lib.concatStringsSep "\n  " found);
true
