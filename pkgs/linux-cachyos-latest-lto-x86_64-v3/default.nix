{ cachyosKernels, lib }:

let
  upstream = cachyosKernels.linuxPackages-cachyos-latest-lto-x86_64-v3;
in
{
  package = upstream.extend (_: prev: {
    kernel = prev.kernel.override (old: {
      structuredExtraConfig = (old.structuredExtraConfig or {}) // (with lib.kernel; {
        # nixpkgs enables allocation profiling. Compiling it out saves the
        # per-allocation accounting and its page and slab metadata.
        MEM_ALLOC_PROFILING = lib.mkForce no;

        # Boot loads large modules such as amdgpu. Zstd trades a larger module
        # tree for less CPU time decompressing those modules during startup.
        MODULE_COMPRESS_XZ = lib.mkForce no;
        MODULE_COMPRESS_ZSTD = lib.mkForce yes;
        MODULE_COMPRESS_ALL = lib.mkForce yes;
        MODULE_DECOMPRESS = lib.mkForce yes;

        # The desktop uses zram for swap without writeback or recompression.
        # It has no use for per-slot access timestamps or debugfs block_state.
        ZRAM_TRACK_ENTRY_ACTIME = lib.mkForce no;
        ZRAM_MEMORY_TRACKING = lib.mkForce no;
      });
    });
  });
  buildTarget = packages: packages.kernel;
  upstreamV3 = "CachyOS kernel built upstream for x86_64-v3 (linuxPackages-cachyos-latest-lto-x86_64-v3)";
}
