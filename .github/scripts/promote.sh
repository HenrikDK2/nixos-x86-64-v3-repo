#!/usr/bin/env bash
# Move main to the newest staged commit whose cached packages are ALL in the
# binary cache, then pin them. Stateless: both lanes (fast packages and the
# kernel) call it when they finish, and it decides from the cache alone.
#
# Candidates are the commits between main and staging (staging must descend
# from main; otherwise there is nothing to promote until the next update).
# The push is a plain fast-forward: if main moved meanwhile, git rejects it
# and nothing changes. So main only ever points at a revision whose
# `cachePackages` outputs (except -debug) can all be substituted: a consumer
# that locks main never compiles these packages.
#
# Run from a full clone (fetch-depth: 0) with push access.
set -euo pipefail

readonly system=x86_64-linux
readonly cache_url="${CACHE_URL:-https://nixos-x86-64-v3-repo.cachix.org}"
readonly upstream_url=https://cache.nixos.org
readonly max_candidates="${MAX_CANDIDATES:-8}"
scripts=$(cd "$(dirname "$0")" && pwd)

reconcile_main_pins() {
  local rev
  git fetch -q origin main
  rev=$(git rev-parse FETCH_HEAD)
  echo "Reconciling Cachix pins for main@$rev"
  bash "$scripts/push-to-cache.sh" pin-all "git+file://$PWD?rev=$rev"
}

git fetch -q origin main staging || git fetch -q origin main
main=$(git rev-parse origin/main)
staging=$(git rev-parse -q --verify origin/staging || true)

if [[ -z "$staging" ]] || ! git merge-base --is-ancestor "$main" "$staging"; then
  echo "staging does not descend from main; nothing to promote."
  reconcile_main_pins
  exit 0
fi

cached() {
  local key
  key=$(basename "$1" | cut -c1-32)
  curl -sfI --retry 3 --max-time 30 "$cache_url/$key.narinfo" >/dev/null ||
    curl -sfI --retry 3 --max-time 30 "$upstream_url/$key.narinfo" >/dev/null
}

# Every non-debug output path of every cached package at this commit.
# shellcheck disable=SC2016 # Nix expression, not shell
outputs_of() {
  nix eval --json "git+file://$PWD?rev=$1#cachePackages.$system" --apply '
    ps: builtins.concatLists (builtins.attrValues (builtins.mapAttrs (_: p:
      map (o: p.${o}.outPath) (builtins.filter (o: o != "debug") (p.outputs or [ "out" ]))) ps))' |
    jq -r '.[]'
}

fully_cached() {
  local path paths
  paths=$(outputs_of "$1") || { echo "  evaluation failed"; return 1; }
  [[ -n "$paths" ]] || return 1
  while IFS= read -r path; do
    if ! cached "$path"; then
      echo "  not cached yet: $path"
      return 1
    fi
  done <<< "$paths"
}

target=""
while IFS= read -r commit; do
  echo "Checking $(git log -1 --format='%h %s' "$commit")"
  if fully_cached "$commit"; then
    target=$commit
    break
  fi
done < <(git rev-list --first-parent --ancestry-path --max-count="$max_candidates" "$main..$staging")

if [[ -z "$target" ]]; then
  echo "No staged commit is fully cached yet; main stays at $(git log -1 --format='%h %s' "$main")."
  reconcile_main_pins
  exit 0
fi

# Fast-forward only. Rejected if main moved since the fetch.
git push origin "$target:refs/heads/main"
echo "main -> $(git log -1 --format='%h %s' "$target")" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"

# Protect what main now uses (and, through --keep-revisions 2, the previous
# main) from Cachix garbage collection.
reconcile_main_pins
