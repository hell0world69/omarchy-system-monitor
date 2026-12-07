#!/usr/bin/env bash
# Emits one comma-separated line per tick (nvidia-smi csv,noheader,nounits):
#   name  usage%  tempC  vramUsedMiB  vramTotalMiB  powerW  powerLimitW
# NVIDIA: a single long-running `nvidia-smi -l` (no process per tick).
# AMD: amdgpu sysfs read with bash builtins, same format. Unknown fields are -1.
# Prints nothing and exits 0 when no supported GPU is found.
# $1 = interval in seconds (default 2, rounded to whole seconds for nvidia-smi).

interval="${1:-2}"
[[ "$interval" =~ ^[0-9]+([.][0-9]+)?$ ]] || interval=2
secs=$(printf '%.0f' "$interval"); [ "$secs" -ge 1 ] 2>/dev/null || secs=1

if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi -L >/dev/null 2>&1; then
  # exec so the shell's Process owns nvidia-smi itself and stopping it leaves nothing behind.
  exec nvidia-smi --query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw,power.limit \
    --format=csv,noheader,nounits -i 0 -l "$secs"
fi

# amdgpu
for c in /sys/class/drm/card*/device; do
  [ -r "$c/gpu_busy_percent" ] || continue
  hw=""; for h in "$c"/hwmon/hwmon*; do [ -d "$h" ] && hw="$h" && break; done
  name="AMD GPU"; [ -r "$c/product_name" ] && read -r name < "$c/product_name"
  while :; do
    u=-1 t=-1 mu=-1 mt=-1 p=-1 pl=-1
    read -r u < "$c/gpu_busy_percent" 2>/dev/null
    read -r mu < "$c/mem_info_vram_used" 2>/dev/null && mu=$((mu / 1048576))
    read -r mt < "$c/mem_info_vram_total" 2>/dev/null && mt=$((mt / 1048576))
    if [ -n "$hw" ]; then
      read -r t < "$hw/temp1_input" 2>/dev/null && t=$((t / 1000))
      { read -r p < "$hw/power1_average" || read -r p < "$hw/power1_input"; } 2>/dev/null && p=$((p / 1000000))
      read -r pl < "$hw/power1_cap" 2>/dev/null && pl=$((pl / 1000000))
    fi
    printf '%s, %s, %s, %s, %s, %s, %s\n' "${name//,/ }" "$u" "$t" "$mu" "$mt" "$p" "$pl"
    sleep "$interval"
  done
fi
exit 0
