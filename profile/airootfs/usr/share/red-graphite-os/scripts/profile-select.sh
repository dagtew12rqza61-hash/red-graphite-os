#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
DESKTOP_DIR="$ROOT/profiles/desktops"
WM_DIR="$ROOT/profiles/window-managers"
CATALOG="$WM_DIR/catalog.json"
BASE_MANIFEST="$ROOT/profiles/common/base.packages"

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
if item.get("status") not in {"vanilla", "verified"}:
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
if item.get("status") == "verified":
    config_source = item.get("config_source")
    if not isinstance(config_source, str) or not config_source:
        raise SystemExit("Verified preset has no config_source")
    config_path = (catalog.parent.parent.parent / config_source).resolve()
    preset_root = (wm_dir / "presets").resolve()
    if preset_root not in config_path.parents or not config_path.is_dir():
        raise SystemExit("Verified preset config_source is missing or outside presets/")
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

collect_packages() {
  local kind="$1" id="$2" package
  local -A seen=()
  while IFS= read -r package; do
    [[ -n "$package" && -z "${seen[$package]:-}" ]] || continue
    seen["$package"]=1
    printf '%s\n' "$package"
  done < <(read_packages "$BASE_MANIFEST")
  while IFS= read -r package; do
    [[ -n "$package" && -z "${seen[$package]:-}" ]] || continue
    seen["$package"]=1
    printf '%s\n' "$package"
  done < <(read_packages "$(resolve_profile "$kind" "$id")")
}

expand_packages() {
  local package expanded item
  local -A seen=()
  while IFS= read -r package; do
    [[ -n "$package" ]] || continue
    expanded="$(pacman -Sgq -- "$package" 2>/dev/null || true)"
    if [[ -n "$expanded" ]]; then
      while IFS= read -r item; do
        [[ -n "$item" && -z "${seen[$item]:-}" ]] || continue
        seen["$item"]=1
        printf '%s\n' "$item"
      done <<< "$expanded"
    else
      pacman -Si -- "$package" >/dev/null 2>&1 || fail "Package or group unavailable in configured repositories: $package"
      [[ -z "${seen[$package]:-}" ]] || continue
      seen["$package"]=1
      printf '%s\n' "$package"
    fi
  done
}

display_manager() {
  case "$1:$2" in
    de:kde-plasma|de:lxqt|wm:*) printf '%s\n' sddm.service ;;
    de:gnome) printf '%s\n' gdm.service ;;
    de:xfce|de:cinnamon|de:mate) printf '%s\n' lightdm.service ;;
    *) fail "No display-manager rule for $1/$2" ;;
  esac
}

session_pattern() {
  case "$1:$2" in
    de:kde-plasma) printf '%s\n' 'startplasma' ;;
    de:gnome) printf '%s\n' 'gnome-session' ;;
    de:xfce) printf '%s\n' 'startxfce4' ;;
    de:lxqt) printf '%s\n' 'startlxqt' ;;
    de:cinnamon) printf '%s\n' 'cinnamon-session' ;;
    de:mate) printf '%s\n' 'mate-session' ;;
    wm:hyprland-vanilla) printf '%s\n' '[Hh]yprland' ;;
    wm:mangowm-vanilla) printf '%s\n' 'mango' ;;
    wm:sway-vanilla) printf '%s\n' 'sway' ;;
    wm:i3-vanilla) printf '%s\n' 'i3' ;;
    wm:openbox-vanilla) printf '%s\n' 'openbox(-session)?' ;;
    wm:*)
      local wm
      wm="$(python3 - "$CATALOG" "$2" <<'PY'
import json, pathlib, sys
data=json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
matches=[x for x in data["presets"] if x["id"]==sys.argv[2]]
print(matches[0].get("wm","") if len(matches)==1 else "")
PY
)"
      case "$wm" in
        hyprland) printf '%s\n' '[Hh]yprland' ;;
        mangowm) printf '%s\n' 'mango' ;;
        sway) printf '%s\n' 'sway' ;;
        i3) printf '%s\n' 'i3' ;;
        openbox) printf '%s\n' 'openbox(-session)?' ;;
        *) fail "Unknown window manager in preset: $2" ;;
      esac
      ;;
    *) fail "No session validation rule for $1/$2" ;;
  esac
}

list_profiles() {
  printf '%s\n' 'DESKTOP ENVIRONMENTS'
  for id in kde-plasma gnome xfce lxqt cinnamon mate; do
    printf '  %-14s installable\n' "$id"
  done
  printf '%s\n' 'WINDOW MANAGERS'
  python3 - "$CATALOG" <<'PY'
import json, pathlib, sys
for item in json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))["presets"]:
    status = "installable" if item.get("status") in {"vanilla", "verified"} else "disabled: " + str(item.get("status", "unknown"))
    print(f"  {item['id']:<28} {status}")
PY
}

plan_profile() {
  local kind="$1" id="$2" dm
  local -a packages=()
  command -v pacman >/dev/null 2>&1 || fail "pacman is required to resolve package groups"
  mapfile -t packages < <(collect_packages "$kind" "$id" | expand_packages)
  (("${#packages[@]}" > 0)) || fail "Selected profile has no packages"
  dm="$(display_manager "$kind" "$id")"
  printf 'TYPE: %s\nPROFILE: %s\nDISPLAY_MANAGER: %s\nDIRECT_PACKAGE_COUNT: %s\n' "$kind" "$id" "$dm" "${#packages[@]}"
  printf '%s\n' 'DEPENDENCIES: resolved automatically by pacman'
  printf '%s\n' 'DIRECT PACKAGES:'
  printf '  %s\n' "${packages[@]}"
}

install_profile() {
  local target="$1" kind="$2" id="$3"
  local -a packages=()
  [[ "$EUID" -eq 0 ]] || fail "install must run as root"
  [[ "$target" == /* && -d "$target" ]] || fail "Target root must be an existing absolute directory"
  command -v pacstrap >/dev/null 2>&1 || fail "pacstrap is required"
  command -v pacman >/dev/null 2>&1 || fail "pacman is required"
  mapfile -t packages < <(collect_packages "$kind" "$id" | expand_packages)
  (("${#packages[@]}" > 0)) || fail "Selected profile has no packages"
  printf 'Installing %s selected packages: %s\n' "${#packages[@]}" "${packages[*]}"
  pacstrap -K "$target" "${packages[@]}"
  command -v genfstab >/dev/null 2>&1 || fail "genfstab is required to write the target fstab"
  local fstab_tmp
  fstab_tmp="$(mktemp)"
  if ! genfstab -U "$target" > "$fstab_tmp" || [[ ! -s "$fstab_tmp" ]]; then
    rm -f "$fstab_tmp"
    fail "Failed to generate target /etc/fstab; check that root and boot partitions are mounted"
  fi
  if [[ -f "$target/etc/fstab" ]]; then
    cp -a -- "$target/etc/fstab" "$target/etc/fstab.red-graphite-backup.$(date -u +%Y%m%dT%H%M%SZ)"
  fi
  install -m 644 "$fstab_tmp" "$target/etc/fstab"
  rm -f "$fstab_tmp"
}

check_target() {
  local target="$1" kind="$2" id="$3" package found=0 entry pattern
  [[ "$target" == /* && -d "$target" ]] || fail "Target root must be an existing absolute directory"
  command -v pacman >/dev/null 2>&1 || fail "pacman is required"
  while IFS= read -r package; do
    pacman --root "$target" -Q "$package" >/dev/null 2>&1 || fail "Package is not installed in target: $package"
  done < <(collect_packages "$kind" "$id" | expand_packages)
  pattern="$(session_pattern "$kind" "$id")"
  local -a session_dirs=("$target/usr/share/xsessions" "$target/usr/share/wayland-sessions")
  for entry in "${session_dirs[@]}"/*.desktop; do
    [[ -f "$entry" ]] || continue
    if grep -Eq "^Exec=.*${pattern}([[:space:]]|$)" "$entry"; then found=1; break; fi
  done
  (( found == 1 )) || fail "No matching session desktop entry found for $id"
  printf 'Session metadata check passed: %s (%s)\n' "$id" "$kind"
}

apply_wm_config() {
  local target="$1" username="$2" preset_id="$3" wm user_home home_path home_real target_real path found=0 uid gid status config_source config_target backup
  [[ "$EUID" -eq 0 ]] || fail "configure must run as root"
  [[ "$target" == /* && -d "$target" ]] || fail "Target root must be an existing absolute directory"
  [[ "$username" =~ ^[a-z_][a-z0-9_-]*[$]?$ ]] || fail "Invalid target username"
  target_real="$(realpath -e -- "$target")"
  local passwd_entry
  passwd_entry="$(awk -F: -v user="$username" '$1 == user { print; exit }' "$target_real/etc/passwd")"
  [[ -n "$passwd_entry" ]] || fail "Target user does not exist: $username"
  IFS=: read -r _ _ uid gid _ user_home _ <<< "$passwd_entry"
  [[ "$uid" =~ ^[0-9]+$ && "$gid" =~ ^[0-9]+$ ]] || fail "Invalid target user IDs"
  [[ "$user_home" == /home/* && "$user_home" != *'/../'* && "$user_home" != */.. ]] || fail "Target user must have a home directory under /home"
  home_path="$target_real$user_home"
  mkdir -p "$home_path"
  home_real="$(realpath -e -- "$home_path")"
  [[ "$home_real" == "$target_real/home/"* ]] || fail "Target user home resolves outside the target root"
  home_path="$home_real"
  for path in "$home_path/.config" "$home_path/.local" "$home_path/.local/state" "$home_path/.local/state/red-graphite-os" "$home_path/.local/state/red-graphite-os/backups" "$home_path/.local/state/red-graphite-os/backups/window-managers"; do
    [[ ! -L "$path" ]] || fail "Refusing to write through a symlink in target home: $path"
    mkdir -p "$path"
    [[ "$(realpath -e -- "$path")" == "$home_path/"* ]] || fail "Target user directory resolves outside home: $path"
  done
  wm="${preset_id%-vanilla}"
  [[ "$wm" != "$preset_id" ]] || wm="$(python3 - "$CATALOG" "$preset_id" <<'PY'
import json, pathlib, sys
data=json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
matches=[x for x in data["presets"] if x["id"]==sys.argv[2]]
print(matches[0]["wm"] if len(matches)==1 else "")
PY
)"
  case "$wm" in hyprland|mangowm|sway|i3|openbox) ;; *) fail "Unknown WM preset: $preset_id" ;; esac
  status="$(python3 - "$CATALOG" "$preset_id" <<'PY'
import json, pathlib, sys
data=json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
matches=[x for x in data["presets"] if x["id"]==sys.argv[2]]
print(matches[0].get("status","") if len(matches)==1 else "")
PY
)"
  [[ "$status" == vanilla || "$status" == verified ]] || fail "Preset is not installable: $preset_id"
  for path in "$home_path/.config/hypr" "$home_path/.config/mango" "$home_path/.config/sway" "$home_path/.sway" "$home_path/.config/i3" "$home_path/.i3" "$home_path/.config/openbox"; do
    if [[ -e "$path" || -L "$path" ]]; then found=1; break; fi
  done
  if (( found == 1 )); then
    HOME="$home_path" XDG_CONFIG_HOME="$home_path/.config" XDG_STATE_HOME="$home_path/.local/state" RG_WM_SYSTEM_CONFIG_ROOT="$target_real" bash "$ROOT/scripts/wm-config.sh" backup
    backup="$(find "$home_path/.local/state/red-graphite-os/backups/window-managers" -maxdepth 1 -type f -name 'wm-config-*.tar.gz' -printf '%T@ %p\n' | sort -nr | head -n1 | cut -d' ' -f2-)"
    [[ -n "$backup" ]] && chown "$uid:$gid" "$backup" && chmod 600 "$backup"
  fi
  if [[ "$status" == vanilla ]]; then
    HOME="$home_path" XDG_CONFIG_HOME="$home_path/.config" XDG_STATE_HOME="$home_path/.local/state" RG_WM_SYSTEM_CONFIG_ROOT="$target_real" \
      bash "$ROOT/scripts/wm-config.sh" seed "$wm"
  else
    read -r config_source config_target < <(python3 - "$CATALOG" "$preset_id" "$ROOT" <<'PY'
import json, pathlib, sys
data=json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
item=next((x for x in data["presets"] if x["id"]==sys.argv[2]),None)
if not item: raise SystemExit("Unknown preset")
source=item.get("config_source","")
target=item.get("config_target","")
root=pathlib.Path(sys.argv[3]).resolve()
src=(root/source).resolve()
preset_root=(root/"profiles/window-managers/presets").resolve()
if not source or preset_root not in src.parents or not src.is_dir(): raise SystemExit("Unsafe or missing verified config_source")
if target not in {".config/hypr",".config/mango",".config/sway",".config/i3",".config/openbox"}: raise SystemExit("Unsupported config_target")
print(src, target)
PY
)
    path="$home_path/$config_target"
    rm -rf -- "$path"
    mkdir -p "$(dirname "$path")"
    cp -a -- "$config_source" "$path"
  fi
  case "$wm" in
    hyprland) path="$home_path/.config/hypr" ;;
    mangowm) path="$home_path/.config/mango" ;;
    sway) path="$home_path/.config/sway" ;;
    i3) path="$home_path/.config/i3" ;;
    openbox) path="$home_path/.config/openbox" ;;
  esac
  if [[ -e "$path" && ! -L "$path" ]]; then chown -R "$uid:$gid" "$path"; fi
}


create_user() {
  local target="$1" username="$2" password
  [[ "$EUID" -eq 0 ]] || fail "create-user must run as root"
  [[ "$target" == /* && -d "$target" ]] || fail "Target root must be an existing absolute directory"
  [[ "$username" =~ ^[a-z_][a-z0-9_-]*[$]?$ ]] || fail "Invalid username"
  [[ -x "$target/usr/bin/useradd" && -x "$target/usr/bin/chpasswd" ]] || fail "Base system is not installed in target root"
  if chroot "$target" id "$username" >/dev/null 2>&1; then
    printf 'User already exists; left unchanged: %s\n' "$username"
    return 0
  fi
  IFS= read -r -s password || fail "Password input is required"
  [[ "${#password}" -ge 8 ]] || fail "Password must contain at least 8 characters"
  printf '\n'
  chroot "$target" useradd -m -G wheel,audio,video,storage -s /bin/bash "$username"
  printf '%s:%s\n' "$username" "$password" | chroot "$target" chpasswd
  unset password
  mkdir -p "$target/etc/sudoers.d"
  printf '%%wheel ALL=(ALL:ALL) ALL\n' > "$target/etc/sudoers.d/10-wheel"
  chmod 440 "$target/etc/sudoers.d/10-wheel"
  chroot "$target" visudo -cf /etc/sudoers.d/10-wheel >/dev/null || fail "sudoers validation failed"
  printf 'Created user %s and enabled wheel sudo access.\n' "$username"
}

configure_profile() {
  local target="$1" kind="$2" id="$3" username="${4:-}" service
  [[ "$EUID" -eq 0 ]] || fail "configure must run as root"
  [[ "$target" == /* && -d "$target" ]] || fail "Target root must be an existing absolute directory"
  service="$(display_manager "$kind" "$id")"
  command -v systemctl >/dev/null 2>&1 || fail "systemctl is required"
  systemctl --root "$target" enable NetworkManager.service >/dev/null || fail "Failed to enable NetworkManager.service in target root"
  systemctl --root "$target" enable "$service" >/dev/null || fail "Failed to enable $service in target root"
  if [[ "$kind" == wm ]]; then
    [[ -n "$username" ]] || fail "WM configuration requires the target username"
    apply_wm_config "$target" "$username" "$id"
  fi
  printf 'Configured %s; enabled %s\n' "$id" "$service"
}

usage() {
  cat <<'USAGE'
Usage:
  profile-select.sh list
  profile-select.sh resolve <de|wm> <profile-id>
  profile-select.sh plan <de|wm> <profile-id>
  profile-select.sh install <target-root> <de|wm> <profile-id>
  profile-select.sh configure <target-root> <de|wm> <profile-id> [username]
  profile-select.sh check <target-root> <de|wm> <profile-id>
  profile-select.sh create-user <target-root> <username>  # reads password from stdin
USAGE
}

case "${1:-}" in
  list) [[ $# -eq 1 ]] || fail "list takes no arguments"; list_profiles ;;
  resolve) [[ $# -eq 3 ]] || fail "resolve requires <de|wm> <profile-id>"; read_packages "$(resolve_profile "$2" "$3")" ;;
  plan) [[ $# -eq 3 ]] || fail "plan requires <de|wm> <profile-id>"; plan_profile "$2" "$3" ;;
  install) [[ $# -eq 4 ]] || fail "install requires <target-root> <de|wm> <profile-id>"; install_profile "$2" "$3" "$4" ;;
  configure) [[ $# -ge 4 && $# -le 5 ]] || fail "configure requires <target-root> <de|wm> <profile-id> [username]"; configure_profile "$2" "$3" "$4" "${5:-}" ;;
  check) [[ $# -eq 4 ]] || fail "check requires <target-root> <de|wm> <profile-id>"; check_target "$2" "$3" "$4" ;;
  create-user) [[ $# -eq 3 ]] || fail "create-user requires <target-root> <username>"; create_user "$2" "$3" ;;
  -h|--help|help|"") usage ;;
  *) usage >&2; fail "Unknown command: $1" ;;
esac
