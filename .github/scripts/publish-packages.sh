#!/usr/bin/env bash
set -euo pipefail

package=$(jq -Rn --arg name "${1:?expected a package name}" '$name')
# ^* includes non-default outputs such as kernel modules and headers.
outputs=$(nix build ".#cachePackages.x86_64-linux.${package}^*" \
  --no-link --print-out-paths --print-build-logs)
[[ -n "$outputs" ]]
paths=()
while IFS= read -r path; do
  [[ "$path" == *-debug ]] || paths+=("$path")
done <<< "$outputs"

if (( ${#paths[@]} )); then
  cachix push nixos-x86-64-v3-repo "${paths[@]}"
fi
