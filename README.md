# nixos-x86-64-v3-repo

Packages for x86-64-v3. CI checks for updates hourly and publishes selected build outputs to Cachix.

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

Stage the file with Git, then run `nix build .#hello-x86_64-v3`. Run
`nix flake check` to check the package outputs and compiler-flag handling.
Recipe arguments come from nixpkgs. Request `inputs` to access flake sources
or `recipeName` to use the directory name as a derivation’s `pname`.

| Recipe field | Meaning | Default |
| --- | --- | --- |
| `package` | Value exposed by the overlay, usually a derivation | Required |
| `buildTarget` | Function selecting a buildable derivation from that value | Identity |
| `cache` | Include the build target in Cachix publication | `true` |

`tune settings package` works with an existing derivation or the result of
`stdenv.mkDerivation`. Enable `c` for C/C++ and `rust` for Rust.
Both preserve existing compiler flags. Set `optLevel` for the optimization
level and `extraCFlags` for additional C/C++ flags. For Cargo release
profiles, use `cargoOptLevel`, `cargoLto`, and `cargoCodegenUnits`. An explicit
Cargo optimization level takes precedence over `optLevel` for Rust.
For CMake, `cmakeIpo = true` enables interprocedural optimization.

Mesa shows an upstream override. The kernel exposes its upstream package set and uses
`buildTarget = packages: packages.kernel;` to select the derivation.

### GitHub release binaries

A prebuilt archive uses the same one-file layout. Define
`githubReleaseBinary { name = recipeName; repo = "owner/project"; ... }`
in `pkgs/<name>/default.nix`. See the [Proton recipe](pkgs/proton-cachyos-x86_64-v3/default.nix) for a complete example.

- `tag` contains one `{version}` placeholder and defaults to `"{version}"`.
  CI reads the version from the latest release tag.
- `asset` is the exact filename, optionally containing `{version}`.
  For example, `"tool-{version}-linux.tar.gz"` selects one Linux archive.
- CI owns the literal `release` block with `version`, `hash` (downloaded
  archive), and `outHash` (installed tree). An empty `outHash` requests a new measurement.
- `steamCompatibilityTool.id` installs a Steam tool under its stable ID. The
  archive directory must match the asset filename without `.tar.xz`, and the
  VDF must contain that directory name as its quoted tool ID.
- `postFetch` is optional. Use it when the unpacked archive needs a different
  layout. The updater runs the same transformation as the installed package.
