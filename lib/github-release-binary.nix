{ fetchurl, fetchzip, lib }:

{ name, repo, asset, tag ? "{version}", release, postFetch ? "", meta ? {} }:

assert lib.assertMsg (builtins.length (lib.splitString "{version}" tag) == 2) "tag must contain one {version} placeholder";
let
  expand = builtins.replaceStrings [ "{version}" ] [ release.version ];
  # Pin the archive separately so the updater and the consumer use identical bytes.
  archive = fetchurl {
    url = "https://github.com/${repo}/releases/download/${lib.escapeURL (expand tag)}/${lib.escapeURL (expand asset)}";
    inherit (release) hash;
  };
in
{
  cache = false;
  update = { inherit repo tag asset release; };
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
