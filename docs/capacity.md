# Capacity: CI time and Cachix storage

Measured 2026-12-16 from the GitHub Actions history (runs since 2026-10-20) and
the cache's narinfo files. Runner: GitHub-hosted `ubuntu-latest`, 4 vCPU,
16 GB RAM, ~14 GB free disk, 6-hour job limit.

## Build time per package

| Package | Median | Worst | Notes |
| --- | ---: | ---: | --- |
| `linux-cachyos-latest-lto-x86_64-v3` | ~128 min | >180 min | 113, 123, 132, 176 min; cancelled at the old 180-min timeout on 12-01, 12-02, 12-07, 12-12, 12-13. Rebuilt whenever nixpkgs or the CachyOS kernel flake moves. |
| `mesa-x86_64-v3` | 25 min | 25 min | Rebuilt whenever nixpkgs moves. |
| `lookapp-lto-x86_64-v3` | 10 min | 13 min | Rebuilt whenever nixpkgs or lookapp moves (see README). |
| `stilraPackages` | not measured | | Never built in CI yet. A local round (all ~20 components, fat LTO, 6 threads) takes 7-10 min; expect roughly 20-40 min on the runner. Measure after the first runs. |
| `proton-cachyos-x86_64-v3` | ~1 min | | Prebuilt release, not cached (`cache = false`); fetched from GitHub by consumers. |

The kernel used to share one concurrency group with everything else, so every
other update waited up to three hours behind it. It now has its own lane
(`build-kernel.yml`, 350-minute timeout).

## Storage per revision (compressed, zstd, as stored in Cachix)

What a new revision adds: the package outputs plus closure members that
cache.nixos.org does not have.

| Package | Per revision | Contents |
| --- | ---: | --- |
| Kernel | 453 MiB | `dev` 259 MiB, `modules` 179 MiB, `out` 16 MiB |
| Mesa | 123 MiB | `out` 78, `opencl` 20, `cross_tools` 17, `spirv2dxil` 9 MiB (`debug` is never pushed) |
| lookapp | 17 MiB | |
| Stilra | ~35 MiB | the components; plus ~280 MiB for its Rust toolchain (rust-overlay, a runtime reference), only when the toolchain changes |
| Dotfiles CI (other repo, same cache) | ~160 MiB | mostly tidal-hifi (138 MiB) and steam-unwrapped (19 MiB) |

## Steady state

Every package output on `main` is pinned with `--keep-revisions 2` (current and
previous `main`), so the protected set is about:

    kernel 2 x 453 + Mesa 2 x 123 + lookapp 2 x 17 + Stilra (2 x 35 + 280..560)
    + dotfiles 2 x 160  ~=  1.9 - 2.2 GiB

That is well under the 5 GB free plan. Unpinned paths (superseded staging
builds, about 0.6 GB per nixpkgs bump) fill the rest and are collected
least-recently-used first once the account reaches its limit. Cachix only
collects when the account is full, and pins protect the closures `main` uses,
so a full cache is normal and harmless.

Storage use and the pinned total are on the account's
[Garbage Collection page](https://app.cachix.org/garbage-collection)
(Summary tab). The public API does not report sizes, so CI only records what
each run pushed (`push-to-cache.sh summary`, warning above 3 GiB per run).

If the pinned total ever exceeds ~4 GB (it would take e.g. a second kernel
variant), use the R2 fallback below.

## Latency: Stilra commit to "dotfiles can switch"

With the `stilra-updated` dispatch from Stilra's CI (see README):

1. Waiting for a running fast-lane run: 0 min usually, up to ~45 min.
2. Update and discovery: ~3 min.
3. Stilra build and push: ~20-40 min (estimate, see above).
4. Promote: ~2 min. `main` now points at the Stilra update.

About 30-50 minutes in total, worst case about 1.5 hours. A nixpkgs or kernel
bump in progress does not delay it: those inputs are staged in a later commit
(`stage-updates.sh`) and only that commit waits for the kernel lane.

Without the dispatch, Stilra updates arrive with the next scheduled run. The
cron asks for one run per hour, but GitHub dropped most of them: between
2026-10-20 and 2026-12-16 the median gap between scheduled runs was 7 hours
(90th percentile 14 hours). The dispatch is therefore the reliable trigger.

A nixpkgs bump reaches `main` after the kernel lane (2-3 hours), together with
Mesa. If nixpkgs moves again while the kernel builds, the kernel lane rebuilds
for the newer revision; `main` keeps the last fully cached one meanwhile.

## Cloudflare R2 fallback (not enabled)

Only needed if the pinned set outgrows the free plan. R2 has 10 GB free storage
and no egress fees. One-time setup:

1. Create an R2 bucket (e.g. `nix-cache`) and an API token with
   Object Read & Write on it. Note the account ID.
2. `nix key generate-secret --key-name nix-cache-r2-1 > r2.key` and
   `nix key convert-secret-to-public < r2.key` (public key for consumers).
3. Repository secrets: `R2_SIGNING_KEY` (contents of `r2.key`),
   `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`; variable `R2_ACCOUNT_ID`.
4. In `push-to-cache.sh`, `push_paths`: after `cachix push`, sign and copy:
   `nix store sign --key-file "$key" "$@"` and
   `nix copy --to "s3://nix-cache?endpoint=https://$R2_ACCOUNT_ID.r2.cloudflarestorage.com&region=auto&compression=zstd" "$@"`.
5. Make the bucket readable through a public R2 domain and add it plus the
   public key to `modules/default.nix` (`extra-substituters`,
   `extra-trusted-public-keys`).

R2 has no pins: clean up with an object lifecycle rule or a script that keeps
the closures of the last two `main` revisions.

## Other levers (not implemented)

- Self-hosted runner on the desktop for the kernel lane (16 threads instead of
  4: well under an hour). Run it in `builds.slice` so it cannot disturb games,
  and restrict it to `push`/`schedule`/`repository_dispatch` events of this
  repository so pull requests from forks never run on the machine.
- ccache for the kernel (`ccacheStdenv`); changes the derivation, so only with
  a deliberate decision.
- A prebuilt upstream CachyOS kernel binary as a later option, which would
  remove the kernel build (and most of the storage) entirely.
