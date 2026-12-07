#!/usr/bin/env bash
set -Eeuo pipefail

have() {
  command -v "$1" >/dev/null 2>&1
}

section() {
  printf '\n===== %s =====\n' "$1"
}

section "SYSTEM"
printf 'Date: %s\n' "$(date -Is)"
printf 'Kernel: %s\n' "$(uname -sr)"
printf 'Architecture: %s\n' "$(uname -m)"
if [[ -d /sys/firmware/efi ]]; then
  printf 'Firmware: UEFI\n'
else
  printf 'Firmware: Legacy BIOS or unknown\n'
fi

section "CPU"
if have lscpu; then
  lscpu | grep -E '^(Architecture|CPU\(s\)|Model name|Vendor ID|Flags):' || true
fi

section "MEMORY"
if have free; then
  free -h
fi

section "GRAPHICS AND AUDIO"
if have lspci; then
  lspci -nnk | grep -A3 -Ei 'VGA compatible|3D controller|Display controller|Audio device' || true
fi

section "NETWORK"
if have ip; then
  ip -brief link
fi
if have rfkill; then
  rfkill list || true
fi

section "USB"
if have lsusb; then
  lsusb
fi

section "BLOCK DEVICES (NO SERIAL NUMBERS)"
if have lsblk; then
  lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,MODEL
fi
