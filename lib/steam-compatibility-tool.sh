# shellcheck shell=bash
# Sourced by fetchzip so substituteInPlace is available from stdenv.
upstream_id=$1
tool_id=$2
for component in "$upstream_id" "$tool_id"; do
  case "$component" in
    ''|.|..|*/*) echo "Invalid Steam tool directory name: '$component'" >&2; exit 1 ;;
  esac
done

root="${out:?}/$upstream_id"
vdf="$root/compatibilitytool.vdf"
if [[ ! -d "$root" || -L "$root" ]]; then
  echo "Expected archive directory '$upstream_id'" >&2
  exit 1
fi
# A matching display_name alone is insufficient: Steam looks up the tool key.
if ! awk -v key="\"$upstream_id\"" '
  $1 == key && (NF == 1 || $2 == "{" || index($2, "//") == 1) { found = 1 }
  END { exit !found }
' "$vdf"; then
  echo "Expected quoted tool ID '$upstream_id' in $vdf" >&2
  exit 1
fi

if [[ "$upstream_id" != "$tool_id" ]]; then
  substituteInPlace "$vdf" --replace-fail "\"$upstream_id\"" "\"$tool_id\""
fi
parent="$out/share/steam/compatibilitytools.d"
mkdir -p "$parent"
mv -T -- "$root" "$parent/$tool_id"
