{ cachyosKernels }:

{
  package = cachyosKernels.linuxPackages-cachyos-latest-lto-x86_64-v3;
  buildTarget = packages: packages.kernel;
}
