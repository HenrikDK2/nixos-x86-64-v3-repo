{ inputs, pkgs, lib, linkFarmFromDrvs }:

# Stilra's own overlay (pkgs.stilraPackages), which its NixOS and Home Manager
# modules use when present. Built from the same pkgs as the system's, so the
# cached components are exactly the ones a switch needs. Stilra's overlayWith
# applies the flags to its dependency layer and every component through one
# RUSTFLAGS and one NIX_CFLAGS_COMPILE value, matching lib/tune.nix. The C flags
# reach C that dependencies compile through the cc crate (wayland-backend).
{
  package = (inputs.stilra.lib.overlayWith {
    extraRustflags = (import ../../lib/flags.nix).rust;
    extraCFlags = lib.concatStringsSep " " (import ../../lib/flags.nix).c;
  } pkgs pkgs).stilraPackages;
  buildTarget = packages: linkFarmFromDrvs "stilra-packages"
    (lib.filter lib.isDerivation (lib.attrValues packages));
}
