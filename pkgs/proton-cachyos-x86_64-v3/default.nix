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
    version = "11.0-20261203";
    hash = "sha256-81GiyylbgexgKtoL9WND2oI8Sb2FYsloA2L3BY7okuI=";
    outHash = "sha256-APC6hb0mQ1paiTToqcKcGDBihxJEkJ18zpkHS58XJhk=";
  };

  # Steam and Faugus select the tool by this stable ID across Proton updates.
  steamCompatibilityTool.id = recipeName;

  meta = {
    description = "CachyOS Proton for x86_64-v3";
    platforms = [ "x86_64-linux" ];
  };
}
