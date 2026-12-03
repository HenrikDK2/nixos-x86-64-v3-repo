{ fetchurl, fetchzip, lib }:

{ name, repo, asset, tag ? "{version}", release, steamCompatibilityTool ? null, postFetch ? "", meta ? {} }:

assert lib.assertMsg (builtins.length (lib.splitString "{version}" tag) == 2) "tag must contain one {version} placeholder";
let
  expand = builtins.replaceStrings [ "{version}" ] [ release.version ];
  filename = expand asset;
  steamLayout = lib.optionalString (steamCompatibilityTool != null) (
    assert lib.assertMsg (lib.hasSuffix ".tar.xz" filename) "Steam layout expects a .tar.xz archive";
    "source ${./steam-compatibility-tool.sh} ${lib.escapeShellArgs [
      (lib.removeSuffix ".tar.xz" filename)
      steamCompatibilityTool.id
    ]}"
  );
  # Pin the archive separately so the updater and the consumer use identical bytes.
  archive = fetchurl {
    url = "https://github.com/${repo}/releases/download/${lib.escapeURL (expand tag)}/${lib.escapeURL filename}";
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
    postFetch = lib.concatStringsSep "\n" (lib.filter (s: s != "") [ steamLayout postFetch ]);
    inherit meta;
    passthru.version = release.version;
  };
}
