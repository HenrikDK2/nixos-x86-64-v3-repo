{ githubReleaseBinary, recipeName }:

# Upstream ships this build prebuilt for x86-64-v3; nothing compiles here.
{ upstreamV3 = "prebuilt CachyOS x86_64_v3 release archive"; } //
githubReleaseBinary {
  name = recipeName;
  repo = "CachyOS/proton-cachyos";
  tag = "cachyos-{version}-slr";
  asset = "proton-cachyos-{version}-slr-x86_64_v3.tar.xz";

  # CI owns the pin. hash checks the archive and outHash checks the Steam tree.
  release = {
    version = "11.0-20261204";
    hash = "sha256-h11fT9gq/J8KEnAHMJL9hIVeMry3tIl59uTrLK+4cuk=";
    outHash = "sha256-GQJXMAWgLX7sdXj7mwxdRqhGhME7JhPaxt8+/DBkb2A=";
  };

  # Steam and Faugus select the tool by this stable ID across Proton updates.
  steamCompatibilityTool.id = recipeName;

  meta = {
    description = "CachyOS Proton for x86_64-v3";
    platforms = [ "x86_64-linux" ];
  };
}
