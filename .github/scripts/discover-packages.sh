#!/usr/bin/env bash
set -euo pipefail

target='.#cachePackages.x86_64-linux'
names=$(nix eval --json "$target" --apply builtins.attrNames)
matrix='[]'

is_cached() {
  local drv outputs path
  # Evaluation failure also schedules a worker so the package gets its own
  # diagnostics and other packages still get a chance to publish.
  drv=$(nix eval --raw "$1.drvPath") || return 1
  outputs=$(nix-store -q --outputs "$drv") || return 1
  [[ -n "$outputs" ]] || return 1
  while IFS= read -r path; do
    [[ "$path" == *-debug ]] && continue
    nix path-info --store "$CACHE_URL" "$path" >/dev/null 2>&1 || return 1
  done <<< "$outputs"
}

while IFS= read -r quoted_name; do
  if is_cached "$target.$quoted_name"; then
    echo "Cached: $quoted_name"
  else
    matrix=$(jq -c --argjson name "$quoted_name" '. + [$name]' <<< "$matrix")
  fi
done < <(jq -c '.[]' <<< "$names")

echo "packages=$matrix" >> "$GITHUB_OUTPUT"
