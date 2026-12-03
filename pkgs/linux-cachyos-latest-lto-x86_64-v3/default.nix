{ cachyosKernels, lib }:

let
  upstream = cachyosKernels.linuxPackages-cachyos-latest-lto-x86_64-v3;
in
{
  package = upstream.extend (_: prev: {
    kernel = prev.kernel.override (old: {
      structuredExtraConfig = (old.structuredExtraConfig or {}) // (with lib.kernel; {
        MEM_ALLOC_PROFILING = lib.mkForce no;
        MODULE_COMPRESS_XZ = lib.mkForce no;
        MODULE_COMPRESS_ZSTD = lib.mkForce yes;
        MODULE_COMPRESS_ALL = lib.mkForce yes;
        MODULE_DECOMPRESS = lib.mkForce yes;
        ZRAM_TRACK_ENTRY_ACTIME = lib.mkForce no;
        ZRAM_MEMORY_TRACKING = lib.mkForce no;
      });
    });
  });
  buildTarget = packages: packages.kernel;
}
