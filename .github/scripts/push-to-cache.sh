#!/usr/bin/env bash
# The only place that writes to the binary cache.
#
#   push-to-cache.sh push NAME PATH...    upload PATHs (and their closures)
#   push-to-cache.sh pin NAME PATH        pin PATH as NAME
#   push-to-cache.sh pin-all [FLAKE]      pin every cached package output of
#                                         FLAKE (default: the working directory)
#   push-to-cache.sh summary LEDGER...    total the pushed bytes of a run and
#                                         warn above PUSH_BUDGET_BYTES
#
# Licence gate (fail closed): NAME must evaluate to `true` in
# `cacheLicenses.x86_64-linux` of the flake in the working directory
# (lib/licenses.nix). Anything else - false, a missing entry, an evaluation
# error - refuses the push. Never publish software whose licence does not
# allow redistribution.
#
# What is uploaded: the runtime closures of PATH, without `-debug` outputs and
# without anything cache.nixos.org or the cache already has. Build-only inputs
# (compilers, sources) are never in a runtime closure. The rest of the closure
# is needed: a consumer must be able to substitute all of it, and Cachix only
# pins paths whose closure it can serve.
#
# Pin policy: main is the only thing consumers lock, so promote.sh pins every
# package output of main after moving it, under the package name ("NAME" for
# `out`, "NAME.OUTPUT" otherwise) with --keep-revisions 2: the current and the
# previous main stay protected from Cachix garbage collection, everything else
# (superseded staging builds) is collected least-recently-used first when the
# account reaches its 5 GB limit. A pin only gets a new revision when the
# output changed. See docs/capacity.md for sizes.
#
# Pushed bytes (compressed, as stored) are appended to $PUSH_LEDGER as
# "NAME<TAB>PATH<TAB>BYTES" lines; `summary` adds them up per run.
#
# Target: Cachix (CACHE_NAME, default nixos-x86-64-v3-repo; token from
# CACHIX_AUTH_TOKEN). To move to another store, change push_paths, pin_path
# and CACHE_URL; nothing else writes to the cache. docs/capacity.md describes
# the Cloudflare R2 fallback should the pinned set outgrow the free plan.
set -euo pipefail

readonly system=x86_64-linux
readonly cache_name="${CACHE_NAME:-nixos-x86-64-v3-repo}"
readonly cache_url="${CACHE_URL:-https://$cache_name.cachix.org}"
readonly upstream_url=https://cache.nixos.org
readonly keep_revisions="${PIN_KEEP_REVISIONS:-2}"
readonly budget_bytes="${PUSH_BUDGET_BYTES:-3221225472}"

die() {
  echo "::error::push-to-cache: $*" >&2
  exit 1
}

require_licence() {
  local name=$1 quoted allowed
  quoted=$(jq -Rn --arg name "$name" '$name')
  allowed=$(nix eval --json ".#cacheLicenses.$system.$quoted" 2>/dev/null) || allowed=null
  [[ "$allowed" == true ]] ||
    die "$name: licence does not allow redistribution (cacheLicenses = $allowed); not pushing"
}

has_narinfo() {
  curl -sfI --retry 3 --max-time 30 "$1/$(basename "$2" | cut -c1-32).narinfo" >/dev/null
}

file_size() {
  curl -sf --retry 3 --max-time 30 "$cache_url/$(basename "$1" | cut -c1-32).narinfo" |
    awk '/^FileSize:/ { print $2 }'
}

push_paths() {
  cachix push "$cache_name" "$@"
}

pin_path() {
  cachix pin "$cache_name" "$1" "$2" --keep-revisions "$keep_revisions"
}

missing() {
  local path
  while IFS= read -r path; do
    [[ "$path" == *-debug ]] && continue
    has_narinfo "$cache_url" "$path" && continue
    has_narinfo "$upstream_url" "$path" && continue
    printf '%s\n' "$path"
  done
}

push() {
  local name=$1 path bytes
  shift
  (( $# )) || die "$name: nothing to push"
  require_licence "$name"

  local roots=()
  for path in "$@"; do
    [[ "$path" == *-debug ]] || roots+=("$path")
  done
  (( ${#roots[@]} )) || die "$name: only debug outputs"

  local todo=()
  mapfile -t todo < <(nix path-info --recursive "${roots[@]}" | missing)
  if (( ${#todo[@]} == 0 )); then
    echo "$name: everything is already cached."
    return
  fi

  echo "$name: pushing ${#todo[@]} path(s) to $cache_name"
  push_paths "${todo[@]}"

  for path in "${todo[@]}"; do
    bytes=$(file_size "$path") || bytes=0
    printf '%s\t%s\t%s\n' "$name" "$path" "${bytes:-0}" >> "${PUSH_LEDGER:-/dev/null}"
  done
}

pin() {
  local name=$1 path=$2
  has_narinfo "$cache_url" "$path" || die "$name: $path is not in $cache_name; not pinning"

  # Cachix needs the output and its closure in this runner's Nix store.
  # Realise the exact output from signed caches, with all builds disabled.
  nix-store --realise "$path" \
    --option substitute true \
    --option substituters "$cache_url $upstream_url" \
    --option max-jobs 0 \
    --option builders '' >/dev/null ||
    die "$name: could not substitute $path; not pinning"

  pin_path "$name" "$path"
}

# shellcheck disable=SC2016 # Nix expression, not shell
pin_all() {
  local flake=${1:-.} outputs pins name path current
  outputs=$(nix eval --json "$flake#cachePackages.$system" --apply '
    ps: builtins.concatLists (builtins.attrValues (builtins.mapAttrs (name: p:
      map (o: { name = if o == "out" then name else "${name}.${o}"; path = p.${o}.outPath; })
        (builtins.filter (o: o != "debug") (p.outputs or [ "out" ]))) ps))')
  pins=$(curl -sf --retry 3 --max-time 60 "https://app.cachix.org/api/v1/cache/$cache_name/pin") ||
    die "could not read the pins of $cache_name"

  while IFS=$'\t' read -r name path; do
    current=$(jq -r --arg name "$name" \
      'map(select(.name == $name))[0].lastRevision.storePath // ""' <<< "$pins")
    # Compare hashes: orphaned revisions lack the name suffix.
    if [[ "$(basename "$current" | cut -c1-32)" == "$(basename "$path" | cut -c1-32)" ]]; then
      echo "Pinned already: $name"
    else
      pin "$name" "$path"
    fi
  done < <(jq -r '.[] | [.name, .path] | @tsv' <<< "$outputs")
}

summary() {
  local total=0
  (( $# )) || set -- /dev/null
  total=$(cat "$@" | awk -F'\t' '{ s += $3 } END { printf "%d", s }')
  {
    echo "### Pushed to $cache_name"
    if (( total == 0 )); then
      echo "Nothing new."
    else
      echo '| Package | Paths | MiB (compressed) |'
      echo '| --- | ---: | ---: |'
      cat "$@" | awk -F'\t' '{ n[$1]++; s[$1] += $3 }
        END { for (p in n) printf "| %s | %d | %.0f |\n", p, n[p], s[p] / 1048576 }'
      printf '\nTotal: %.0f MiB (budget %.0f MiB per run).\n' \
        "$(( total / 1048576 ))" "$(( budget_bytes / 1048576 ))"
    fi
    echo
    echo "Storage use and pinned size: https://app.cachix.org/garbage-collection (5 GB free plan, see docs/capacity.md)."
  } >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
  if (( total > budget_bytes )); then
    echo "::warning::This run pushed $(( total / 1048576 )) MiB to $cache_name, above the $(( budget_bytes / 1048576 )) MiB budget. Check docs/capacity.md."
  fi
}

case "${1:-}" in
  push) shift; push "${1:?expected a package name}" "${@:2}" ;;
  pin) shift; pin "${1:?expected a pin name}" "${2:?expected a store path}" ;;
  pin-all) shift; pin_all "${1:-.}" ;;
  summary) shift; summary "$@" ;;
  *) die "usage: push-to-cache.sh push NAME PATH... | pin NAME PATH | pin-all [FLAKE] | summary LEDGER..." ;;
esac
