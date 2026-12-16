{ inputs, pkgs, lib, linkFarmFromDrvs }:

# Stilra's own overlay (pkgs.stilraPackages), which its NixOS and Home Manager
# modules use when present. Built from the same pkgs as the system's, so the
# cached components are exactly the ones a switch needs. Stilra brings its own
# compiler settings: no x86-64-v3 tuning here.
{
  package = (inputs.stilra.overlays.default pkgs pkgs).stilraPackages;
  buildTarget = packages: linkFarmFromDrvs "stilra-packages"
    (lib.filter lib.isDerivation (lib.attrValues packages));
}
