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

[[ -f "$ROOT/profiles/common/base.packages" ]] || fail "Missing common base package manifest"
[[ -f "$PROFILE/airootfs/usr/local/bin/rg-installer" ]] || fail "Missing live installer launcher"
[[ -f "$PROFILE/airootfs/usr/share/applications/red-graphite-installer.desktop" ]] || fail "Missing live desktop installer entry"
[[ -f "$PROFILE/airootfs/usr/share/red-graphite-os/scripts/installer-wizard.sh" ]] || fail "Missing staged installer wizard"
[[ -f "$PROFILE/airootfs/etc/systemd/system/getty@tty1.service.d/override.conf" ]] || fail "Missing live graphical autologin override"
grep -qx zenity "$PROFILE/packages.x86_64" || fail "Zenity is required for the graphical installer"
[[ -f "$PROFILE/syslinux/syslinux.cfg" ]] || fail "Missing BIOS syslinux configuration"
[[ -f "$PROFILE/grub/grub.cfg" ]] || fail "Missing UEFI GRUB configuration"

bash -n "$PROFILE/profiledef.sh"
bash -n "$PROFILE/airootfs/usr/local/bin/rg-installer"
bash -n "$PROFILE/airootfs/root/.bash_profile" "$PROFILE/airootfs/root/.xinitrc"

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
  shellcheck "$ROOT/scripts/"*.sh "$ROOT/tests/"*.sh "$ROOT/profile/airootfs/usr/local/bin/rg-installer" "$ROOT/profile/airootfs/usr/share/red-graphite-os/scripts/"*.sh "$ROOT/profile/airootfs/root/.bash_profile" "$ROOT/profile/airootfs/root/.xinitrc"
else
  printf 'WARN: shellcheck is not installed; skipped shell lint.\n' >&2
fi

while IFS=: read -r source staged; do
  cmp -s "$ROOT/$source" "$ROOT/$staged" || fail "Live ISO asset is stale: $staged"
done <<'ASSETS'
scripts/profile-select.sh:profile/airootfs/usr/share/red-graphite-os/scripts/profile-select.sh
scripts/wm-config.sh:profile/airootfs/usr/share/red-graphite-os/scripts/wm-config.sh
scripts/installer-wizard.sh:profile/airootfs/usr/share/red-graphite-os/scripts/installer-wizard.sh
profiles/common/base.packages:profile/airootfs/usr/share/red-graphite-os/profiles/common/base.packages
profiles/window-managers/catalog.json:profile/airootfs/usr/share/red-graphite-os/profiles/window-managers/catalog.json
profiles/desktops/kde-plasma.packages:profile/airootfs/usr/share/red-graphite-os/profiles/desktops/kde-plasma.packages
profiles/desktops/gnome.packages:profile/airootfs/usr/share/red-graphite-os/profiles/desktops/gnome.packages
profiles/desktops/xfce.packages:profile/airootfs/usr/share/red-graphite-os/profiles/desktops/xfce.packages
profiles/desktops/lxqt.packages:profile/airootfs/usr/share/red-graphite-os/profiles/desktops/lxqt.packages
profiles/desktops/cinnamon.packages:profile/airootfs/usr/share/red-graphite-os/profiles/desktops/cinnamon.packages
profiles/desktops/mate.packages:profile/airootfs/usr/share/red-graphite-os/profiles/desktops/mate.packages
profiles/window-managers/vanilla/hyprland.packages:profile/airootfs/usr/share/red-graphite-os/profiles/window-managers/vanilla/hyprland.packages
profiles/window-managers/vanilla/mangowm.packages:profile/airootfs/usr/share/red-graphite-os/profiles/window-managers/vanilla/mangowm.packages
profiles/window-managers/vanilla/sway.packages:profile/airootfs/usr/share/red-graphite-os/profiles/window-managers/vanilla/sway.packages
profiles/window-managers/vanilla/i3.packages:profile/airootfs/usr/share/red-graphite-os/profiles/window-managers/vanilla/i3.packages
profiles/window-managers/vanilla/openbox.packages:profile/airootfs/usr/share/red-graphite-os/profiles/window-managers/vanilla/openbox.packages
ASSETS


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
allowed_statuses = {"vanilla", "verified", "candidate", "review-required", "planned"}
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
        expected = {"hyprland": "hyprland", "mangowm": "mangowm", "sway": "sway", "i3": "i3-wm", "openbox": "openbox"}[item["wm"]]
        if not packages or packages[0] != expected:
            raise SystemExit(f"Vanilla manifest for {item['id']} must start with upstream package {expected}")
    if item["status"] == "verified":
        source = item.get("config_source")
        target = item.get("config_target")
        if not source or not target:
            raise SystemExit(f"Verified preset {item['id']} requires config_source and config_target")
        source_path = path.parent.parent.parent / source
        if not source_path.is_dir() or target not in {".config/hypr", ".config/mango", ".config/sway", ".config/i3", ".config/openbox"}:
            raise SystemExit(f"Verified preset {item['id']} has unsafe config deployment paths")
print(f"Validated {len(presets)} window-manager presets.")
PY
  python3 "$ROOT/scripts/validate-preset-evidence.py" "$ROOT" "$CATALOG"
fi

if [[ -f "$ROOT/tests/profile-select.sh" ]]; then
  bash "$ROOT/tests/profile-select.sh"
fi

if [[ -f "$ROOT/tests/wm-config.sh" ]]; then
  bash "$ROOT/tests/wm-config.sh"
fi

if [[ -f "$ROOT/tests/verification-gate.sh" ]]; then
  bash "$ROOT/tests/verification-gate.sh"
fi

printf 'Validation passed.\n'
