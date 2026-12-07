#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
DESKTOP_DIR="$ROOT/profiles/desktops"
WM_DIR="$ROOT/profiles/window-managers"
CATALOG="$WM_DIR/catalog.json"

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

valid_id() { [[ "$1" =~ ^[a-z0-9][a-z0-9-]*$ ]]; }

resolve_profile() {
  local kind="$1" id="$2" manifest
  valid_id "$id" || fail "Invalid profile ID: $id"
  case "$kind" in
    de)
      case "$id" in
        kde-plasma|gnome|xfce|lxqt|cinnamon|mate) manifest="$DESKTOP_DIR/$id.packages" ;;
        *) fail "Unknown desktop environment: $id" ;;
      esac
      ;;
    wm)
      python3 - "$CATALOG" "$id" "$WM_DIR" <<'PY'
import json
import pathlib
import sys

catalog = pathlib.Path(sys.argv[1])
profile_id = sys.argv[2]
wm_dir = pathlib.Path(sys.argv[3]).resolve()
data = json.loads(catalog.read_text(encoding="utf-8"))
matches = [item for item in data.get("presets", []) if item.get("id") == profile_id]
if len(matches) != 1:
    raise SystemExit(f"Unknown window-manager preset: {profile_id}")
item = matches[0]
if item.get("status") != "vanilla":
    raise SystemExit(f"Preset is not installable (status={item.get('status', 'missing')}): {profile_id}")
manifest_value = item.get("package_manifest")
if not isinstance(manifest_value, str) or not manifest_value:
    raise SystemExit(f"Preset has no package manifest: {profile_id}")
relative = pathlib.Path(manifest_value)
if relative.is_absolute() or ".." in relative.parts:
    raise SystemExit("Unsafe package manifest path")
manifest = (catalog.parent / relative.relative_to("profiles/window-managers")).resolve()
if wm_dir not in manifest.parents or not manifest.is_file():
    raise SystemExit(f"Package manifest is missing or outside WM directory: {manifest_value}")
print(manifest)
PY
      return $?
      ;;
    *) fail "Profile type must be de or wm" ;;
  esac
  [[ -f "$manifest" ]] || fail "Package manifest not found: $manifest"
  printf '%s\n' "$manifest"
}

read_packages() {
  local manifest="$1" line
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="${line//[$'\t\r']/}"
    line="${line// /}"
    [[ -z "$line" ]] && continue
    [[ "$line" =~ ^[a-zA-Z0-9@._+-]+$ ]] || fail "Invalid package entry: $line"
    printf '%s\n' "$line"
  done < "$manifest"
}

list_profiles() {
  printf '%s\n' 'DESKTOP ENVIRONMENTS'
  for id in kde-plasma gnome xfce lxqt cinnamon mate; do printf '  %-12s installable\n' "$id"; done
  printf '%s\n' 'WINDOW MANAGERS'
  python3 - "$CATALOG" <<'PY'
import json
import pathlib
import sys
for item in json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))["presets"]:
    status = "installable" if item.get("status") == "vanilla" else "disabled: " + str(item.get("status", "unknown"))
    print(f"  {item['id']:<28} {status}")
PY
}

check_target() {
  local target="$1" kind="$2" id="$3" manifest package found=0 entry
  [[ "$target" == /* && -d "$target" ]] || fail "Target root must be an existing absolute directory"
  manifest="$(resolve_profile "$kind" "$id")"
  while IFS= read -r package; do
    pacman --root "$target" -Q "$package" >/dev/null 2>&1 || fail "Package is not installed in target: $package"
  done < <(read_packages "$manifest")

  local -a session_dirs=("$target/usr/share/xsessions" "$target/usr/share/wayland-sessions")
  local exec_pattern
  case "$kind:$id" in
    de:kde-plasma) exec_pattern='startplasma' ;;
    de:gnome) exec_pattern='gnome-session' ;;
    de:xfce) exec_pattern='startxfce4' ;;
    de:lxqt) exec_pattern='startlxqt' ;;
    de:cinnamon) exec_pattern='cinnamon-session' ;;
    de:mate) exec_pattern='mate-session' ;;
    wm:hyprland-vanilla) exec_pattern='[Hh]yprland' ;;
    wm:mangowm-vanilla) exec_pattern='mango' ;;
    wm:sway-vanilla) exec_pattern='sway' ;;
    wm:i3-vanilla) exec_pattern='i3' ;;
    wm:openbox-vanilla) exec_pattern='openbox' ;;
    *) fail "No session validation rule for $kind/$id" ;;
  esac
  for entry in "${session_dirs[@]}"/*.desktop; do
    [[ -f "$entry" ]] || continue
    if grep -Eq "^Exec=.*${exec_pattern}([[:space:]]|$)" "$entry"; then found=1; break; fi
  done
  (( found == 1 )) || fail "No matching session desktop entry found for $id"
  printf 'Session metadata check passed: %s (%s)\n' "$id" "$kind"
}

install_profile() {
  local target="$1" kind="$2" id="$3" manifest
  local -a packages=()
  [[ "$EUID" -eq 0 ]] || fail "install must run as root"
  [[ "$target" == /* ]] || fail "Target root must be an absolute path"
  [[ -d "$target" ]] || fail "Target root does not exist: $target"
  command -v pacstrap >/dev/null 2>&1 || fail "pacstrap is required"
  command -v pacman >/dev/null 2>&1 || fail "pacman is required"
  manifest="$(resolve_profile "$kind" "$id")"
  mapfile -t packages < <(read_packages "$manifest")
  (("${#packages[@]}" > 0)) || fail "Selected profile has no packages"
  pacman -Si -- "${packages[@]}" >/dev/null || fail "One or more selected packages are unavailable in configured repositories"
  printf 'Installing only selected profile packages: %s\n' "${packages[*]}"
  pacstrap "$target" "${packages[@]}"
}

apply_wm_config() {
  local target="$1" username="$2" wm="$3" user_home home_path home_real target_real path found=0 preset
  [[ "$EUID" -eq 0 ]] || fail "apply must run as root"
  [[ "$target" == /* && -d "$target" ]] || fail "Target root must be an existing absolute directory"
  [[ "$username" =~ ^[a-z_][a-z0-9_-]*[$]?$ ]] || fail "Invalid target username"
  case "$wm" in
    hyprland|mangowm|sway|i3|openbox) ;;
    *) fail "Unknown window manager: $wm" ;;
  esac
  target_real="$(realpath -e -- "$target")"
  user_home="$(awk -F: -v user="$username" '$1 == user { print $6; exit }' "$target_real/etc/passwd")"
  [[ "$user_home" == /home/* && "$user_home" != *'/../'* && "$user_home" != */.. ]] || fail "Target user must have a home directory under /home"
  home_path="$target_real$user_home"
  mkdir -p "$home_path"
  home_real="$(realpath -e -- "$home_path")"
  [[ "$home_real" == "$target_real/home/"* ]] || fail "Target user home resolves outside the target root"
  home_path="$home_real"
  case "$wm" in
    hyprland) preset=hyprland-vanilla ;;
    mangowm) preset=mangowm-vanilla ;;
    sway) preset=sway-vanilla ;;
    i3) preset=i3-vanilla ;;
    openbox) preset=openbox-vanilla ;;
  esac
  resolve_profile wm "$preset" >/dev/null
  for path in "$home_path/.config/hypr" "$home_path/.config/mango" "$home_path/.config/sway" "$home_path/.sway" "$home_path/.config/i3" "$home_path/.i3" "$home_path/.config/openbox"; do
    if [[ -e "$path" || -L "$path" ]]; then found=1; break; fi
  done
  if (( found == 1 )); then
    HOME="$home_path" XDG_CONFIG_HOME="$home_path/.config" XDG_STATE_HOME="$home_path/.local/state" RG_WM_SYSTEM_CONFIG_ROOT="$target_real" bash "$ROOT/scripts/wm-config.sh" backup
  fi
  HOME="$home_path" XDG_CONFIG_HOME="$home_path/.config" XDG_STATE_HOME="$home_path/.local/state" RG_WM_SYSTEM_CONFIG_ROOT="$target_real" bash "$ROOT/scripts/wm-config.sh" seed "$wm"
}

usage() {
  cat <<'USAGE'
Usage:
  profile-select.sh list
  profile-select.sh resolve <de|wm> <profile-id>
  profile-select.sh install <target-root> <de|wm> <profile-id>
  profile-select.sh check <target-root> <de|wm> <profile-id>
  profile-select.sh apply <target-root> <username> <wm>

Commands:
  list       List all DEs and WM presets with installability status.
  resolve    Print only the selected profile's package names.
  install    Install only the selected packages into an existing target root.
  check      Verify installed packages and a matching session desktop entry.
  apply      Back up existing user WM configs, then seed Vanilla defaults.

Third-party WM presets are rejected unless their catalog status is explicitly
"vanilla". Session metadata validation does not replace an actual VM login test.
USAGE
}

case "${1:-}" in
  list) [[ $# -eq 1 ]] || fail "list takes no arguments"; list_profiles ;;
  resolve) [[ $# -eq 3 ]] || fail "resolve requires <de|wm> <profile-id>"; read_packages "$(resolve_profile "$2" "$3")" ;;
  install) [[ $# -eq 4 ]] || fail "install requires <target-root> <de|wm> <profile-id>"; install_profile "$2" "$3" "$4" ;;
  check) [[ $# -eq 4 ]] || fail "check requires <target-root> <de|wm> <profile-id>"; check_target "$2" "$3" "$4" ;;
  apply) [[ $# -eq 4 ]] || fail "apply requires <target-root> <username> <wm>"; apply_wm_config "$2" "$3" "$4" ;;
  -h|--help|help|"") usage ;;
  *) usage >&2; fail "Unknown command: $1" ;;
esac
