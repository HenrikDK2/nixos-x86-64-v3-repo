#!/usr/bin/env bash
# publish-packages.sh NAME [CHECK...]
# Build a cached package, build the flake checks that guard it (from
# discover-packages.sh), and only then hand it to push-to-cache.sh.
set -euo pipefail

name=${1:?expected a package name}
shift
package=$(jq -Rn --arg name "$name" '$name')
# ^* includes non-default outputs such as kernel modules and headers.
outputs=$(nix build ".#cachePackages.x86_64-linux.${package}^*" \
  --no-link --print-out-paths --print-build-logs)
[[ -n "$outputs" ]]
mapfile -t paths <<< "$outputs"

for check in "$@"; do
  echo "Check: $check"
  nix build --no-link --print-build-logs ".#checks.x86_64-linux.$check"
done

bash "$(dirname "$0")/push-to-cache.sh" push "$name" "${paths[@]}"
