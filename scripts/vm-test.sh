#!/usr/bin/env bash
set -Eeuo pipefail

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'USAGE'
Usage:
  vm-test.sh create-disk <disk.qcow2> [size]
  vm-test.sh live <image.iso>
  vm-test.sh installed <disk.qcow2>

QEMU test profile:
  4 GiB RAM, 2 vCPUs, virtio graphics/network, USB keyboard and tablet mouse.
  KVM is used when available; otherwise QEMU falls back to TCG.
USAGE
}

command -v qemu-system-x86_64 >/dev/null 2>&1 || fail "qemu-system-x86_64 is required"
action="${1:-}"
case "$action" in
  create-disk)
    [[ $# -ge 2 && $# -le 3 ]] || fail "create-disk requires <disk.qcow2> [size]"
    command -v qemu-img >/dev/null 2>&1 || fail "qemu-img is required"
    disk="$2"
    size="${3:-32G}"
    [[ "$disk" == /* ]] || disk="$PWD/$disk"
    [[ ! -e "$disk" ]] || fail "Refusing to overwrite existing disk: $disk"
    qemu-img create -f qcow2 "$disk" "$size"
    ;;
  live|installed)
    [[ $# -eq 2 ]] || fail "$action requires one image path"
    media="$2"
    [[ -f "$media" ]] || fail "Image not found: $media"
    if [[ -w /dev/kvm ]]; then
      accel=(-enable-kvm)
    else
      accel=(-accel tcg)
      printf 'WARN: KVM is unavailable; using software emulation.\n' >&2
    fi
    common=(
      -machine q35
      -m 4096
      -smp 2
      "${accel[@]}"
      -device virtio-vga
      -device qemu-xhci
      -device usb-kbd
      -device usb-tablet
      -netdev "user,id=net0"
      -device "virtio-net-pci,netdev=net0"
    )
    if [[ "$action" == live ]]; then
      exec qemu-system-x86_64 "${common[@]}" -cdrom "$media" -boot order=d -snapshot
    fi
    exec qemu-system-x86_64 "${common[@]}" -drive "file=$media,if=virtio,format=qcow2"
    ;;
  -h|--help|help|"") usage ;;
  *) usage >&2; fail "Unknown command: $action" ;;
esac
