{ githubReleaseBinary, recipeName, writeShellScript }:

let
  # Steam and Faugus select the tool by this stable ID across Proton updates.
  prepareSteamTool = writeShellScript "prepare-proton-steam-tool" /* bash */ ''
    id="proton-cachyos-x86_64-v3"
    parent="$out/share/steam/compatibilitytools.d"
    shopt -s nullglob
    roots=("$out"/proton-cachyos-*-x86_64_v3)
    if [[ ''${#roots[@]} != 1 || ! -d "''${roots[0]}" ]]; then
      echo "Expected one Proton directory at the root of the archive" >&2
      exit 1
    fi
    root="''${roots[0]}"
    substituteInPlace "$root/compatibilitytool.vdf" \
      --replace-fail "\"''${root##*/}\"" "\"$id\""
    mkdir -p "$parent"
    mv -T "$root" "$parent/$id"
  '';
in
githubReleaseBinary {
  name = recipeName;
  repo = "CachyOS/proton-cachyos";
  assetPattern = "proton-cachyos-[0-9][A-Za-z0-9._-]*-slr-x86_64_v3[.]tar[.]xz";
  versionPattern = "cachyos-(.+)-slr";

  # CI owns the pin. hash checks the archive and outHash checks the Steam tree.
  release = {
    version = "11.0-20261015";
    tag = "cachyos-11.0-20261015-slr";
    asset = "proton-cachyos-11.0-20261015-slr-x86_64_v3.tar.xz";
    hash = "sha256-TxJb19LHJNx9LQVTykLxjGcCKmAG6GKf5/eNFgqevfs=";
    outHash = "sha256-Ywz9BraAoWMnGw5jn89uGs+zuJdLp+8FPIqRlyfdeyc=";
  };

  # Source the hook inside stdenv so it can use substituteInPlace.
  postFetch = "source ${prepareSteamTool}";

  meta = {
    description = "CachyOS Proton for x86_64-v3";
    platforms = [ "x86_64-linux" ];
  };
}
