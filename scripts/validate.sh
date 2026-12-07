#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE="$ROOT/profile"

fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

for required in profiledef.sh pacman.conf packages.x86_64; do
  [[ -f "$PROFILE/$required" ]] || fail "Missing profile/$required"
done

[[ -f "$PROFILE/syslinux/syslinux.cfg" ]] || fail "Missing BIOS syslinux configuration"
[[ -f "$PROFILE/grub/grub.cfg" ]] || fail "Missing UEFI GRUB configuration"

bash -n "$PROFILE/profiledef.sh"

while IFS= read -r manifest; do
  [[ -f "$manifest" ]] || continue
  duplicates="$(grep -Ev '^[[:space:]]*(#|$)' "$manifest" | sort | uniq -d || true)"
  [[ -z "$duplicates" ]] || fail "Duplicate entries in $manifest: $duplicates"

  while IFS= read -r package; do
    [[ -z "$package" || "$package" == \#* ]] && continue
    [[ "$package" =~ ^[a-zA-Z0-9@._+-]+$ ]] || fail "Invalid entry in $manifest: $package"
  done < "$manifest"
done < <(find "$ROOT/profile" "$ROOT/profiles" -type f -name '*.packages' -print 2>/dev/null | sort)

for script in "$ROOT"/scripts/*.sh; do
  bash -n "$script"
done

if command -v shellcheck >/dev/null 2>&1; then
  shellcheck "$ROOT/scripts/"*.sh
else
  printf 'WARN: shellcheck is not installed; skipped shell lint.\n' >&2
fi

printf 'Validation passed.\n'
