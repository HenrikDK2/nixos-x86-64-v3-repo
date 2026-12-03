{ fetchurl, fetchzip, lib }:

{ name, repo, assetPattern, versionPattern ? "(.*)", release, postFetch ? "", meta ? {} }:

let
  # Pin the archive separately so the updater and the consumer use identical bytes.
  archive = fetchurl {
    url = "https://github.com/${repo}/releases/download/${lib.escapeURL release.tag}/${lib.escapeURL release.asset}";
    inherit (release) hash;
  };
in
{
  cache = false;
  update = { inherit repo assetPattern versionPattern release; };
  package = fetchzip {
    name = "${name}-${release.version}";
    url = "file://${archive}";
    # fetchzip hashes the installed tree after postFetch, including renames and edits.
    hash = release.outHash;
    stripRoot = false;
    inherit postFetch meta;
    passthru.version = release.version;
  };
}
