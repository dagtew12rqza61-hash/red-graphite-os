#!/usr/bin/env bash
set -Eeuo pipefail

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'USAGE'
Usage:
  vm-test.sh create-disk <disk.qcow2> [size]
  vm-test.sh live <image.iso> [--disk <disk.qcow2>] [--uefi]
  vm-test.sh installed <disk.qcow2> [--uefi]

QEMU test profile:
  4 GiB RAM, 2 vCPUs, virtio graphics/network, USB keyboard and tablet mouse.
  KVM is used when available; otherwise QEMU falls back to TCG.
  The live ISO can attach a persistent qcow2 disk for installation.
  Add --uefi to use OVMF firmware for UEFI boot tests.
USAGE
}

vars_file=""
trap '[[ -z "$vars_file" ]] || rm -f "$vars_file"' EXIT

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
    [[ $# -ge 2 ]] || fail "$action requires an image path"
    command -v qemu-system-x86_64 >/dev/null 2>&1 || fail "qemu-system-x86_64 is required"
    media="$2"
    [[ -f "$media" ]] || fail "Image not found: $media"
    shift 2
    uefi=0
    disk=""
    while (($#)); do
      case "$1" in
        --uefi)
          (( uefi == 0 )) || fail "Duplicate --uefi option"
          uefi=1
          shift
          ;;
        --disk)
          [[ "$action" == live ]] || fail "--disk is supported only with live"
          [[ $# -ge 2 ]] || fail "--disk requires a qcow2 path"
          [[ -z "$disk" ]] || fail "Duplicate --disk option"
          disk="$2"
          [[ -f "$disk" ]] || fail "Disk image not found: $disk"
          shift 2
          ;;
        *)
          fail "Unknown option: $1"
          ;;
      esac
    done

    if [[ "$action" == installed && -n "$disk" ]]; then
      fail "Pass the installed disk as the positional image argument"
    fi

    if [[ -w /dev/kvm ]]; then
      accel=(-enable-kvm)
    else
      accel=(-accel tcg)
      printf 'WARN: KVM is unavailable; using software emulation.\n' >&2
    fi

    firmware=()
    vars_file=""
    if (( uefi == 1 )); then
      code=""
      vars=""
      for candidate in /usr/share/edk2/x64/OVMF_CODE.4m.fd /usr/share/edk2/x64/OVMF_CODE.fd /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_CODE.fd; do
        if [[ -f "$candidate" ]]; then code="$candidate"; break; fi
      done
      for candidate in /usr/share/edk2/x64/OVMF_VARS.4m.fd /usr/share/edk2/x64/OVMF_VARS.fd /usr/share/OVMF/OVMF_VARS_4M.fd /usr/share/OVMF/OVMF_VARS.fd; do
        if [[ -f "$candidate" ]]; then vars="$candidate"; break; fi
      done
      [[ -n "$code" && -n "$vars" ]] || fail "OVMF firmware not found; install edk2-ovmf (Arch) or ovmf (Debian/Ubuntu)"
      vars_file="$(mktemp)"
      cp "$vars" "$vars_file"
      firmware=(-drive "if=pflash,format=raw,readonly=on,file=$code" -drive "if=pflash,format=raw,file=$vars_file")
    fi

    common=(
      -machine q35
      -m 4096
      -smp 2
      "${accel[@]}"
      "${firmware[@]}"
      -device virtio-vga
      -device qemu-xhci
      -device usb-kbd
      -device usb-tablet
      -netdev "user,id=net0"
      -device "virtio-net-pci,netdev=net0"
    )

    set +e
    if [[ "$action" == live ]]; then
      disk_args=()
      snapshot_args=(-snapshot)
      if [[ -n "$disk" ]]; then
        disk_args=(-drive "file=$disk,if=virtio,format=qcow2")
        snapshot_args=()
      fi
      qemu-system-x86_64 "${common[@]}" -cdrom "$media" "${disk_args[@]}" -boot order=d "${snapshot_args[@]}"
      status=$?
    else
      qemu-system-x86_64 "${common[@]}" -drive "file=$media,if=virtio,format=qcow2" -boot order=c
      status=$?
    fi
    set -e
    exit "$status"
    ;;
  -h|--help|help|"") usage ;;
  *) usage >&2; fail "Unknown command: $action" ;;
esac
