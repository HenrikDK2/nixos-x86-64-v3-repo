# nixos-x86-64-v3-repo

Packages rebuilt for x86-64-v3, built nightly by CI and cached on Cachix.

## Add a package

Create `pkgs/<name>/default.nix`. The directory name becomes the overlay
attribute and flake build target. For example, a new `hello-x86_64-v3`
directory needs only this recipe:

```nix
{ hello, tune }:

{
  package = tune { c = true; optLevel = 3; } hello;
}
```

Stage the file with Git, then run `nix build .#hello-x86_64-v3`.
Recipe arguments come from nixpkgs. Request `inputs` to access flake sources
or `recipeName` to use the directory name as a derivation's pname.

| Recipe field | Meaning | Default |
| --- | --- | --- |
| `package` | Value exposed by the overlay, usually a derivation | Required |
| `buildTarget` | Function selecting a buildable derivation from that value | Identity |
| `cache` | Include the build target in Cachix publication | `true` |

`tune settings package` works with an existing derivation or the result of
`stdenv.mkDerivation`. Enable `c` for C/C++ and `rust` for Rust.
Each appends the v3 target flags to existing compiler flags. Set `optLevel`
to request an optimization level (an explicit Cargo release level controls Rust optimization) and `extraCFlags` for package-specific
C/C++ flags. For Cargo release profiles, use `cargoOptLevel`, `cargoLto`, and `cargoCodegenUnits`. For CMake,
`cmakeIpo = true` enables interprocedural optimization.

Mesa shows an upstream override, and Low Latency Layer shows a CMake source
build. Proton installs a pinned prebuilt archive directly and sets
`cache = false`. The kernel exposes its upstream package set and uses
`buildTarget = packages: packages.kernel;` to select the derivation.
