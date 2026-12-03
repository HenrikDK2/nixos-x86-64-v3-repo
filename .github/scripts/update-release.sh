#!/usr/bin/env bash
set -euo pipefail

manifest="$1"
auth=()
old_version="" old_url="" old_hash="" old_digest=""
old_asset_id="" old_updated=""

dir="$(dirname "$manifest")"
output="$dir/release.json"

api="$(jq -er '.releaseApi' "$manifest")"
regex="$(jq -er '.assetRegex' "$manifest")"
version_filter="$(jq -er '.versionJq' "$manifest")"

# Authenticated requests get a far higher GitHub API rate limit.
if [[ "$api" == https://api.github.com/* && -n "${GH_TOKEN:-}" ]]; then
  auth=(-H "Authorization: Bearer $GH_TOKEN")
fi

release="$(curl -fsSL \
  --retry 3 --retry-all-errors --max-time 60 \
  --user-agent "nixos-package-updater" \
  -H "Accept: application/vnd.github+json" \
  "${auth[@]}" "$api")"

tag="$(jq -er '.tag_name' <<< "$release")"
version="$(jq -er "$version_filter" <<< "$release")"

if [[ -z "$version" || "$version" == "null" ]]; then
  echo "::error::Empty version for $dir (check versionJq)"
  exit 1
fi

matches="$(jq -c --arg regex "$regex" \
  '[.assets[] | select(.name | test($regex))]' <<< "$release")"
count="$(jq -r 'length' <<< "$matches")"

if [[ "$count" != 1 ]]; then
  echo "::error::Expected one asset for $dir, found $count"
  jq -r '.[].name' <<< "$matches"
  exit 1
fi

asset="$(jq -c '.[0]' <<< "$matches")"
name="$(jq -er '.name' <<< "$asset")"
url="$(jq -er '.browser_download_url' <<< "$asset")"
digest="$(jq -r '.digest // empty' <<< "$asset")"
# id/updated_at change when an asset is re-uploaded under the same
# name and URL, even when GitHub reports no digest for it.
asset_id="$(jq -r '.id // empty' <<< "$asset")"
updated_at="$(jq -r '.updated_at // empty' <<< "$asset")"

if [[ -f "$output" ]]; then
  old_version="$(jq -r '.version // empty' "$output")"
  old_url="$(jq -r '.url // empty' "$output")"
  old_hash="$(jq -r '.hash // empty' "$output")"
  old_digest="$(jq -r '.digest // empty' "$output")"
  old_asset_id="$(jq -r '.assetId // empty' "$output")"
  old_updated="$(jq -r '.updatedAt // empty' "$output")"
fi

if [[ "$version" == "$old_version" &&
      "$url" == "$old_url" &&
      "$asset_id" == "$old_asset_id" &&
      "$updated_at" == "$old_updated" &&
      -n "$old_hash" &&
      ( -z "$digest" || "$digest" == "$old_digest" ) ]]; then
  if [[ ! -f "$dir/prepare-tree.sh" ]] || jq -e '.outHash | strings | test("^sha256-[A-Za-z0-9+/]{43}=$")' "$output" >/dev/null; then
    echo "Already current: $version"
    exit 0
  fi
fi

echo "Updating ${old_version:-<none>} -> $version ($name)"

# Prefer the digest GitHub already provides; otherwise download and hash.
if [[ "$digest" =~ ^sha256:([[:xdigit:]]{64})$ ]]; then
  hash="$(nix hash convert --hash-algo sha256 --to sri "${BASH_REMATCH[1]}")"
else
  hash="$(nix store prefetch-file --json "$url" | jq -er '.hash')"
fi

if [[ "$hash" != sha256-* ]]; then
  echo "::error::Unexpected hash '$hash' for $dir"
  exit 1
fi

# Write atomically so a crash never leaves a truncated release.json.
tmp="$(mktemp "$dir/.release.XXXXXX")"
trap 'rm -f -- "$tmp"' EXIT
jq -n \
  --arg version "$version" \
  --arg tag "$tag" \
  --arg asset "$name" \
  --arg url "$url" \
  --arg hash "$hash" \
  --arg digest "$digest" \
  --arg assetId "$asset_id" \
  --arg updatedAt "$updated_at" \
  '{version: $version, tag: $tag, asset: $asset, url: $url,
    hash: $hash, digest: $digest,
    assetId: $assetId, updatedAt: $updatedAt}' > "$tmp"
if [[ -f "$dir/prepare-tree.sh" ]]; then
  scratch="$(mktemp -d)"
  trap 'rm -rf -- "$scratch"; rm -f -- "$tmp"' EXIT
  archive="$(nix store prefetch-file --json --expected-hash "$hash" "$url" | jq -er '.storePath')"
  export out="$scratch/tree"
  mkdir "$out"
  tar -xf "$archive" -C "$out"
  chmod -R u+w "$out"
  bash -eu "$dir/prepare-tree.sh"
  # fetchzip verifies the installed tree, including the renamed directory and
  # edited VDF. GitHub’s digest covers the compressed download only.
  out_hash="$(nix hash path "$out")"
  jq --arg hash "$out_hash" '.outHash = $hash' "$tmp" > "$scratch/release.json"
  cat "$scratch/release.json" > "$tmp"
fi
mv "$tmp" "$output"

echo "$(basename "$dir") ${old_version:-new} -> $version" >> "$RUNNER_TEMP/updated.txt"
