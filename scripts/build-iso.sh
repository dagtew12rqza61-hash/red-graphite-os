#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE="$ROOT/profile"
OUT_DIR="${OUT_DIR:-$ROOT/out}"
WORK_DIR="${WORK_DIR:-${TMPDIR:-/tmp}/red-graphite-archiso}"

if (( EUID == 0 )); then
  printf 'Do not run this script as root. Run it as a regular user.\n' >&2
  exit 1
fi

command -v mkarchiso >/dev/null 2>&1 || {
  printf 'mkarchiso not found. Install archiso first.\n' >&2
  exit 1
}

"$ROOT/scripts/validate.sh"
mkdir -p "$OUT_DIR" "$WORK_DIR"

printf 'Building RED GRAPHITE OS from %s\n' "$PROFILE"
mkarchiso -v -w "$WORK_DIR" -o "$OUT_DIR" "$PROFILE"
printf 'Build finished. Output: %s\n' "$OUT_DIR"
