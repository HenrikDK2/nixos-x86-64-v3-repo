{ pkgs, kernel }:

pkgs.runCommand "check-cachyos-kernel-layout" { nativeBuildInputs = [ pkgs.kmod ]; } ''
  config=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build/include/config/auto.conf
  modules=${kernel.modules}/lib/modules/${kernel.modDirVersion}

  for option in MODULE_COMPRESS_ZSTD MODULE_COMPRESS_ALL MODULE_DECOMPRESS ZSTD_DECOMPRESS; do
    grep -Fxq "CONFIG_$option=y" "$config"
  done
  if grep -Eq '^CONFIG_(MEM_ALLOC_PROFILING(_ENABLED_BY_DEFAULT)?|MODULE_COMPRESS_XZ|ZRAM_TRACK_ENTRY_ACTIME|ZRAM_MEMORY_TRACKING)=' "$config"; then
    echo "Unexpected profiling, tracking or XZ module configuration" >&2
    exit 1
  fi

  test -z "$(find "$modules/kernel" -type f ! -name '*.ko.zst' -print -quit)"
  grep -Fq '.ko.zst:' "$modules/modules.dep"
  awk '{ for (i = 1; i <= NF; i++) if ($i !~ /[.]ko[.]zst:?$/) exit 1 }' "$modules/modules.dep"
  test "$(modinfo -F name "$modules/kernel/drivers/gpu/drm/amd/amdgpu/amdgpu.ko.zst")" = amdgpu
  touch "$out"
''
