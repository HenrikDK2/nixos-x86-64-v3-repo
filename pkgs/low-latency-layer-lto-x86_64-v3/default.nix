{ inputs, lib, stdenv, cmake, ninja, vulkan-headers, vulkan-loader,
  vulkan-utility-libraries, tune, recipeName }:

{
  package = tune {
    c = true;
    optLevel = 3;
    cmakeIpo = true;
  } (stdenv.mkDerivation {
    pname = recipeName;
    version = inputs.low-latency-layer.shortRev or "unstable";

    src = inputs.low-latency-layer;

    nativeBuildInputs = [
      cmake
      ninja
    ];

    buildInputs = [
      vulkan-headers
      vulkan-loader
      vulkan-utility-libraries
    ];

    cmakeFlags = [
      "-DCMAKE_BUILD_TYPE=Release"
      "-DVulkan_LIBRARY=${vulkan-loader}/lib/libvulkan.so"
    ];

    meta = {
      description = "Hardware-agnostic Vulkan input latency reduction layer";
      homepage = "https://github.com/Korthos-Software/low_latency_layer";
      license = lib.licenses.mit;
      platforms = [ "x86_64-linux" ];
    };
  });
}
