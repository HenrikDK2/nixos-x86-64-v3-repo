# nixos-x86-64-v3-repo

Packages rebuilt for x86-64-v3 (`-O3`, `-march=x86-64-v3`). CI checks for updates hourly and pushes builds to Cachix, so you don't compile locally.

## Usage

**1. Take nixpkgs (and Stilra) from this flake**

CI builds every package against this flake's own `nixpkgs` (the
nixpkgs-unstable channel tarball). Your system only gets those builds from
Cachix if it evaluates the same nixpkgs, so make your `nixpkgs` follow this
flake, not the other way round:

```nix
# flake.nix
{
  inputs = {
    nixos-x86-64-v3-repo.url = "github:HenrikDK2/nixos-x86-64-v3-repo";
    nixpkgs.follows = "nixos-x86-64-v3-repo/nixpkgs";
    # Optional: the Stilra desktop, built and cached by this flake's CI.
    stilra.follows = "nixos-x86-64-v3-repo/stilra";
  };

  outputs = { nixpkgs, nixos-x86-64-v3-repo, ... }: {
    nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
      modules = [
        nixos-x86-64-v3-repo.nixosModules.default  # overlay + Cachix cache
        ./configuration.nix
      ];
    };
  };
}
```

Do not set `nixos-x86-64-v3-repo.inputs.nixpkgs.follows`: the packages would
then come from a nixpkgs revision CI never built, and you would compile them
(Mesa takes hours on a desktop). `nix flake update` updates this input and
nixpkgs comes along. `main` only ever points at a revision whose packages are
all in Cachix.

**2. Use the packages by name**

```nix
# Kernel
boot.kernelPackages = pkgs.linux-cachyos-latest-lto-x86_64-v3;

# Mesa (needs a CPU with AVX2: Haswell / Zen 1 or newer)
hardware.graphics.package = pkgs.mesa-x86_64-v3;

# Anything else
environment.systemPackages = [ pkgs.lookapp-lto-x86_64-v3 ];
```

The overlay also provides `pkgs.stilraPackages`, Stilra's package set (from
its own overlay, built with your `pkgs`). Stilra's NixOS and Home Manager
modules use it when present, so with `stilra.follows` above the desktop is
substituted, not compiled.

## Packages

Everything in [`pkgs/`](pkgs):

- `linux-cachyos-latest-lto-x86_64-v3`
- `lookapp-lto-x86_64-v3`
- `mesa-x86_64-v3`
- `proton-cachyos-x86_64-v3`
- `stilraPackages` (Stilra's components, built with `-C target-cpu=x86-64-v3` through Stilra's `lib.overlayWith`; needs a Stilra revision that provides it)

## How updates flow

Every hour (and when Stilra's CI sends a `stilra-updated` dispatch) the
"Update packages" workflow updates the inputs and stages them on the
`staging` branch: first everything that does not affect the kernel, last
nixpkgs and the CachyOS kernel flake. The fast lane builds everything except
the kernel; the kernel lane ("Build kernel", 2-3 hours) builds the kernel of
the newest staged commit. After each lane, `main` fast-forwards to the newest
staged commit whose packages are all in Cachix and those outputs are pinned.
So a Stilra or lookapp update reaches `main` in well under an hour, while a
nixpkgs bump (which rebuilds Mesa and the kernel) arrives with the kernel.

lookapp is rebuilt (~10 min) whenever nixpkgs or lookapp moves, i.e. most
days, although its own code rarely changes. That is the price of building it
against the same nixpkgs as the system; it is small (17 MiB per revision).

Times, sizes and the Cachix budget: [docs/capacity.md](docs/capacity.md).
Pushing and the licence gate: [`.github/scripts/push-to-cache.sh`](.github/scripts/push-to-cache.sh).
Only packages whose licence allows redistribution are pushed
([`lib/licenses.nix`](lib/licenses.nix)).

## Adding a package

Create `pkgs/<name>/default.nix`. The folder name becomes the package name.

```nix
{ hello, tune }:

{
  package = tune { c = true; optLevel = 3; } hello;
}
```

Then `git add` it and run `nix build .#<name>`. Push to `main` and CI does the rest.

`tune` options:

| Option | Meaning |
| --- | --- |
| `c = true` / `rust = true` | Apply flags to C/C++ / Rust builds |
| `optLevel` | Optimization level (`-O3`) |
| `extraCFlags` | Extra C/C++ flags |
| `cargoOptLevel`, `cargoLto`, `cargoCodegenUnits` | Cargo release profile |
| `cmakeIpo = true` | CMake interprocedural optimization |

Recipe arguments come from nixpkgs. Also available: `inputs` (flake sources) and `recipeName` (the folder name).

Optional recipe fields: `cache = false` skips Cachix, and `buildTarget` picks which derivation to build (the kernel uses it).

Prebuilt release archives (like Proton) use `githubReleaseBinary`. See [the Proton recipe](pkgs/proton-cachyos-x86_64-v3/default.nix).

## Adding a recipe

Every recipe must carry the x86-64-v3 flags (`lib/flags.nix`, applied by
`lib/tune.nix`). `nix flake check` fails for a compiled recipe without them
(`lib/v3-check.nix`). A recipe that is already built for x86-64-v3 upstream
declares `upstreamV3 = "reason"`: today the CachyOS kernel and the prebuilt
Proton archive.
