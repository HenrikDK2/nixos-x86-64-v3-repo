# Used by fetchzip and by the release updater before hashing the tree.
destination="$out/share/steam/compatibilitytools.d/proton-cachyos-x86_64-v3"
mkdir -p "$(dirname "$destination")"
mv -T "$out"/proton-cachyos-*-x86_64_v3 "$destination"
sed -i -E 's/proton-cachyos-[^"]+-x86_64_v3/proton-cachyos-x86_64-v3/g' \
  "$destination/compatibilitytool.vdf"
grep -Fq '"proton-cachyos-x86_64-v3"' "$destination/compatibilitytool.vdf"
