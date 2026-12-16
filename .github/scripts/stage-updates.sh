#!/usr/bin/env bash
# Stage updates on top of main as up to three commits, pushed to `staging`:
#
#   1. "Update flake inputs"      every input except the kernel inputs
#   2. "Update package releases"  release pins (Proton), see update-releases.py
#   3. "Update nixpkgs and kernel inputs"
#
# Only commit 3 changes the kernel. Stilra, lookapp and Proton updates in
# commits 1-2 can therefore reach main as soon as the fast lane has cached
# them, while the kernel lane (2+ hours) builds commit 3. Mesa and everything
# else built from nixpkgs move with commit 3.
#
# Writes to $GITHUB_OUTPUT:
#   base   = main before this run
#   light  = commit 2 (or base when 1 and 2 are empty)
#   head   = commit 3 (or light when nixpkgs and the kernel did not move)
#   changed = true when head != base
# Never touches main.
set -euo pipefail

readonly kernel_inputs=(nixpkgs nix-cachyos-kernel)

out() { echo "$1=$2" >> "${GITHUB_OUTPUT:-/dev/stdout}"; }

base=$(git rev-parse HEAD)
out base "$base"

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

mapfile -t inputs < <(nix flake metadata --json |
  jq -r '.locks.nodes.root.inputs | keys[]')
light_inputs=()
for input in "${inputs[@]}"; do
  [[ " ${kernel_inputs[*]} " == *" $input "* ]] || light_inputs+=("$input")
done

# 1. Inputs that do not affect the kernel.
if (( ${#light_inputs[@]} )); then
  nix flake update "${light_inputs[@]}"
fi
if ! git diff --quiet -- flake.lock; then
  git commit -qm "Update flake inputs" -- flake.lock
fi

# 2. Release pins. Failures are reported by the workflow (failed.txt); the
# successful updates are still committed.
status=0
nix develop .#release-updater --command python .github/scripts/update-releases.py || status=$?
git add -- ':(glob)pkgs/*/default.nix'
if ! git diff --cached --quiet; then
  body=$(cat "${RUNNER_TEMP:-/tmp}/updated.txt" 2>/dev/null || true)
  git commit -qm "Update package releases" -m "$body"
fi
out light "$(git rev-parse HEAD)"

# 3. nixpkgs and the kernel sources.
nix flake update "${kernel_inputs[@]}"
if ! git diff --quiet -- flake.lock; then
  git commit -qm "Update nixpkgs and kernel inputs" -- flake.lock
fi
head=$(git rev-parse HEAD)
out head "$head"

if [[ "$head" == "$base" ]]; then
  out changed false
  echo "No updates available."
else
  out changed true
  git log --oneline "$base..$head"
  # staging is rebuilt from main on every run; the previous staging commits
  # are either promoted already or superseded by these.
  git push --force origin "HEAD:refs/heads/staging"
fi
exit "$status"
