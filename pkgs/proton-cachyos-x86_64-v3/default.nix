{ fetchzip, lib, recipeName }:

let
  release = lib.importJSON ./release.json;
in
{
  # The upstream binary release can be fetched directly. Hashing the installed
  # tree keeps its store path stable across consumer toolchain updates.
  cache = false;
  package = fetchzip {
    name = "${recipeName}-${release.version}";
    inherit (release) url;
    hash = release.outHash;
    stripRoot = false;
    # Steam and Faugus select Proton by a stable tool ID. Normalize the
    # versioned archive directory and its VDF entry together on each release.
    postFetch = builtins.readFile ./prepare-tree.sh;
    passthru.version = release.version;
    meta = {
      description = "CachyOS Proton for x86_64-v3";
      platforms = [ "x86_64-linux" ];
    };
  };
}
