# nixos-x86-64-v3-repo

Packages rebuilt for x86-64-v3 (`-O3`, `-march=x86-64-v3`). CI checks for updates hourly and pushes builds to Cachix, so you don't compile locally.

## Usage

Real-world example: [HenrikDK2's NixOS config](https://github.com/HenrikDK2/nixos).

**1. Add the flake and its module**

```nix
# flake.nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixos-x86-64-v3-repo = {
      url = "github:HenrikDK2/nixos-x86-64-v3-repo";
      inputs.nixpkgs.follows = "nixpkgs";
    };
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

**2. Use the packages by name**

```nix
# Kernel
boot.kernelPackages = pkgs.linux-cachyos-latest-lto-x86_64-v3;

# Mesa (needs a CPU with AVX2: Haswell / Zen 1 or newer)
hardware.graphics.package = pkgs.mesa-x86_64-v3;

# Anything else
environment.systemPackages = [ pkgs.lookapp-lto-x86_64-v3 ];
```

## Packages

Everything in [`pkgs/`](pkgs):

- `linux-cachyos-latest-lto-x86_64-v3`
- `lookapp-lto-x86_64-v3`
- `mesa-x86_64-v3`
- `proton-cachyos-x86_64-v3`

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
