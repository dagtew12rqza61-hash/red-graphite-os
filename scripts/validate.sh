#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE="$ROOT/profile"
PACKAGES="$PROFILE/packages.x86_64"

fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

[[ -f "$PROFILE/profiledef.sh" ]] || fail "profile/profiledef.sh is missing"
[[ -f "$PROFILE/pacman.conf" ]] || fail "profile/pacman.conf is missing"
[[ -f "$PACKAGES" ]] || fail "profile/packages.x86_64 is missing"

bash -n "$PROFILE/profiledef.sh"
bash -n "$ROOT/scripts/build-iso.sh"

duplicates="$(grep -Ev '^[[:space:]]*(#|$)' "$PACKAGES" | sort | uniq -d || true)"
[[ -z "$duplicates" ]] || fail "Duplicate package entries: $duplicates"

while IFS= read -r package; do
  [[ -z "$package" || "$package" == \#* ]] && continue
  [[ "$package" =~ ^[a-zA-Z0-9@._+-]+$ ]] || fail "Invalid package entry: $package"
done < "$PACKAGES"

if command -v shellcheck >/dev/null 2>&1; then
  shellcheck "$ROOT/scripts/"*.sh
else
  printf 'WARN: shellcheck is not installed; skipped shell lint.\n' >&2
fi

printf 'Validation passed.\n'
