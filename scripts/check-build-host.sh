#!/usr/bin/env bash
set -Eeuo pipefail

fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

[[ -r /etc/arch-release ]] || fail "ISO builds must run on Arch Linux"
(( EUID != 0 )) || fail "Run as a regular user, not root"

for command_name in mkarchiso pacman df; do
  command -v "$command_name" >/dev/null 2>&1 || fail "Missing command: $command_name"
done

pacman -Q archiso >/dev/null 2>&1 || fail "The archiso package is not installed"

available_kib="$(df -Pk "${TMPDIR:-/tmp}" | awk 'NR==2 {print $4}')"
(( available_kib >= 15728640 )) || fail "At least 15 GiB free space is recommended in the temporary filesystem"

printf 'Build host checks passed.\n'
