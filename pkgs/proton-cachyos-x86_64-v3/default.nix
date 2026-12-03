{ githubReleaseBinary, recipeName }:

githubReleaseBinary {
  name = recipeName;
  repo = "CachyOS/proton-cachyos";
  tag = "cachyos-{version}-slr";
  asset = "proton-cachyos-{version}-slr-x86_64_v3.tar.xz";

  # CI owns the pin. hash checks the archive and outHash checks the Steam tree.
  release = {
    version = "11.0-20261015";
    hash = "sha256-TxJb19LHJNx9LQVTykLxjGcCKmAG6GKf5/eNFgqevfs=";
    outHash = "sha256-Ywz9BraAoWMnGw5jn89uGs+zuJdLp+8FPIqRlyfdeyc=";
  };

  # Steam and Faugus select the tool by this stable ID across Proton updates.
  steamCompatibilityTool.id = recipeName;

  meta = {
    description = "CachyOS Proton for x86_64-v3";
    platforms = [ "x86_64-linux" ];
  };
}
