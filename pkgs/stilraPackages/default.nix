{ inputs, pkgs, lib, linkFarmFromDrvs }:

# Stilra's own overlay (pkgs.stilraPackages), which its NixOS and Home Manager
# modules use when present. Built from the same pkgs as the system's, so the
# cached components are exactly the ones a switch needs. Stilra's overlayWith
# applies the flags to its dependency layer and every component through one
# RUSTFLAGS value, matching lib/tune.nix. Stilra's Rust builds compile no C of
# their own, so only the Rust flag is set.
{
  package = (inputs.stilra.lib.overlayWith {
    extraRustflags = (import ../../lib/flags.nix).rust;
  } pkgs pkgs).stilraPackages;
  buildTarget = packages: linkFarmFromDrvs "stilra-packages"
    (lib.filter lib.isDerivation (lib.attrValues packages));
}
