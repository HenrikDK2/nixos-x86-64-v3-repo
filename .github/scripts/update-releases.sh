#!/usr/bin/env bash
set -euo pipefail

updated_file="$RUNNER_TEMP/updated.txt"
failed_file="$RUNNER_TEMP/failed.txt"
: > "$updated_file"
: > "$failed_file"

mapfile -d '' manifests < <(
  find pkgs -type f -name update.json -print0 | sort -z
)

for manifest in "${manifests[@]}"; do
  dir="$(dirname "$manifest")"
  echo "::group::Updating $dir"
  if ! bash "$(dirname "$0")/update-release.sh" "$manifest"; then
    echo "$dir" >> "$failed_file"
  fi
  echo "::endgroup::"
done

{
  echo "### Package updates"
  if [[ -s "$updated_file" ]]; then
    sed 's/^/- /' "$updated_file"
  else
    echo "No package releases changed."
  fi
  if [[ -s "$failed_file" ]]; then
    echo
    echo "### Failed"
    sed 's/^/- /' "$failed_file"
  fi
} >> "$GITHUB_STEP_SUMMARY"
