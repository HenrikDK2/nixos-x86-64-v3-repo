#!/usr/bin/env bash
# Plan a build: which cached packages are missing from the cache, and which
# flake checks guard each of them.
#
# Env: PACKAGES (JSON list) builds only these, EXCLUDE (JSON list) skips
# these; both empty = all. CACHE_URL is the cache to look in.
#
# Output ($GITHUB_OUTPUT): packages = [{ "package": NAME, "checks": [CHECK] }]
# for the missing packages. A check belongs to a package when the check's
# derivation uses one of the package's outputs directly (kernel-layout ->
# kernel); publish-packages.sh builds it before pushing. Checks that use no
# cached package (recipe flags, the Proton tree) are built here, so a broken
# revision publishes nothing.
set -euo pipefail

readonly system=x86_64-linux
target=".#cachePackages.$system"
names=$(nix eval --json "$target" --apply builtins.attrNames)
if [[ -n "${PACKAGES:-}" ]]; then
  names=$(jq -c --argjson only "$PACKAGES" 'map(select(IN($only[])))' <<< "$names")
fi
if [[ -n "${EXCLUDE:-}" ]]; then
  names=$(jq -c --argjson skip "$EXCLUDE" 'map(select(IN($skip[]) | not))' <<< "$names")
fi

drv_of() { nix eval --raw "$1.drvPath"; }

# Direct input derivations of a .drv, as base names (old and new JSON formats).
input_drvs() {
  nix derivation show "$1" |
    jq -r '(.derivations // .) | to_entries[0].value | (.inputs.drvs // .inputDrvs) | keys[]' |
    xargs -rn1 basename
}

declare -A check_inputs
checks=$(nix eval --json ".#checks.$system" --apply builtins.attrNames)
while IFS= read -r check; do
  check_inputs[$check]=$(input_drvs "$(drv_of ".#checks.$system.$check")" | tr '\n' ' ')
done < <(jq -r '.[]' <<< "$checks")

all_names=$(nix eval --json "$target" --apply builtins.attrNames)
free_checks=()
while IFS= read -r check; do
  uses_package=0
  while IFS= read -r name; do
    quoted=$(jq -Rn --arg n "$name" '$n')
    if [[ " ${check_inputs[$check]} " == *" $(basename "$(drv_of "$target.$quoted")") "* ]]; then
      uses_package=1
    fi
  done < <(jq -r '.[]' <<< "$all_names")
  (( uses_package )) || free_checks+=(".#checks.$system.$check")
done < <(jq -r '.[]' <<< "$checks")

if (( ${#free_checks[@]} )); then
  echo "Building checks: ${free_checks[*]}"
  nix build --no-link --print-build-logs "${free_checks[@]}"
fi

is_cached() {
  local drv outputs path
  # Evaluation failure also schedules a worker so the package gets its own
  # diagnostics and other packages still get a chance to publish.
  drv=$(drv_of "$1") || return 1
  outputs=$(nix-store -q --outputs "$drv") || return 1
  [[ -n "$outputs" ]] || return 1
  while IFS= read -r path; do
    [[ "$path" == *-debug ]] && continue
    nix path-info --store "$CACHE_URL" "$path" >/dev/null 2>&1 || return 1
  done <<< "$outputs"
}

matrix='[]'
while IFS= read -r name; do
  quoted=$(jq -Rn --arg n "$name" '$n')
  if is_cached "$target.$quoted"; then
    echo "Cached: $name"
    continue
  fi
  drv=$(basename "$(drv_of "$target.$quoted" 2>/dev/null)" 2>/dev/null || true)
  own=()
  if [[ -n "$drv" ]]; then
    while IFS= read -r check; do
      [[ " ${check_inputs[$check]} " == *" $drv "* ]] && own+=("$check")
    done < <(jq -r '.[]' <<< "$checks")
  fi
  echo "Missing: $name${own[*]:+ (checks: ${own[*]})}"
  matrix=$(jq -c --arg name "$name" --args '. + [{ package: $name, checks: $ARGS.positional }]' \
    <<< "$matrix" "${own[@]}")
done < <(jq -r '.[]' <<< "$names")

echo "packages=$matrix" >> "${GITHUB_OUTPUT:-/dev/stdout}"
