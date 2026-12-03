{ fetchzip, lib, recipeName }:

let
  release = lib.importJSON ./release.json;
in
{
  cache = false;
  package = fetchzip {
    name = "${recipeName}-${release.version}";
    inherit (release) url;
    hash = release.outHash;
    stripRoot = false;
    postFetch = builtins.readFile ./prepare-tree.sh;
    passthru.version = release.version;
    meta = {
      description = "CachyOS Proton for x86_64-v3";
      platforms = [ "x86_64-linux" ];
    };
  };
}
