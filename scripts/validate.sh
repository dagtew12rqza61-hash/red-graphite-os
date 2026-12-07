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

for desktop in kde-plasma gnome xfce lxqt cinnamon mate; do
  [[ -f "$ROOT/profiles/desktops/$desktop.packages" ]] || fail "Missing stock desktop manifest: $desktop"
done

for wm in hyprland mangowm sway i3 openbox; do
  [[ ! -e "$ROOT/profiles/desktops/$wm.packages" ]] || fail "Window-manager manifest must not live in profiles/desktops: $wm"
done

for script in "$ROOT"/scripts/*.sh "$ROOT"/tests/*.sh; do
  [[ -f "$script" ]] || continue
  bash -n "$script"
done

if command -v shellcheck >/dev/null 2>&1; then
  shellcheck "$ROOT/scripts/"*.sh
else
  printf 'WARN: shellcheck is not installed; skipped shell lint.\n' >&2
fi


CATALOG="$ROOT/profiles/window-managers/catalog.json"
if [[ -f "$CATALOG" ]]; then
  python3 - "$CATALOG" <<'PY'
import json
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
data = json.loads(path.read_text(encoding="utf-8"))
if data.get("schema_version") != 1:
    raise SystemExit("Unsupported window-manager catalog schema")
presets = data.get("presets")
if not isinstance(presets, list):
    raise SystemExit("Window-manager catalog presets must be a list")
allowed_wms = {"hyprland", "mangowm", "sway", "i3", "openbox"}
allowed_statuses = {"vanilla", "candidate", "review-required", "planned"}
ids = []
for item in presets:
    if not isinstance(item, dict):
        raise SystemExit("Catalog preset must be an object")
    for field in ("id", "wm", "name", "status", "source", "license"):
        if not item.get(field):
            raise SystemExit(f"Catalog preset is missing {field}")
    if item["wm"] not in allowed_wms:
        raise SystemExit(f"Unknown window manager: {item['wm']}")
    if item["status"] not in allowed_statuses:
        raise SystemExit(f"Unknown preset status: {item['status']}")
    ids.append(item["id"])
if len(ids) != len(set(ids)):
    raise SystemExit("Duplicate window-manager preset IDs")
for item in presets:
    if item["status"] == "vanilla":
        manifest = item.get("package_manifest")
        if not manifest:
            raise SystemExit(f"Vanilla preset {item['id']} has no package_manifest")
        manifest_path = path.parent / manifest.removeprefix("profiles/window-managers/")
        if not manifest_path.is_file():
            raise SystemExit(f"Missing package manifest for {item['id']}: {manifest}")
        packages = [
            line.strip()
            for line in manifest_path.read_text(encoding="utf-8").splitlines()
            if line.strip() and not line.lstrip().startswith("#")
        ]
        if len(packages) != 1:
            raise SystemExit(f"Vanilla manifest for {item['id']} must contain exactly one upstream WM package")
print(f"Validated {len(presets)} window-manager presets.")
PY
fi

if [[ -f "$ROOT/tests/profile-select.sh" ]]; then
  bash "$ROOT/tests/profile-select.sh"
fi

if [[ -f "$ROOT/tests/wm-config.sh" ]]; then
  bash "$ROOT/tests/wm-config.sh"
fi

printf 'Validation passed.\n'
