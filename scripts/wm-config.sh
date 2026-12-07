#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
SYSTEM_ROOT="${RG_WM_SYSTEM_CONFIG_ROOT:-/}"
BACKUP_ROOT="$XDG_STATE_HOME/red-graphite-os/backups/window-managers"

fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

info() {
  printf '[wm-config] %s\n' "$*"
}

[[ -n "${HOME:-}" && "$HOME" == /* ]] || fail "HOME must be an absolute path"
[[ "$XDG_CONFIG_HOME" == "$HOME"/* ]] || fail "XDG_CONFIG_HOME must be inside HOME"
[[ "$XDG_STATE_HOME" == "$HOME"/* ]] || fail "XDG_STATE_HOME must be inside HOME"

system_file() {
  local path="$1"
  printf '%s%s\n' "${SYSTEM_ROOT%/}" "$path"
}

config_dirs() {
  case "$1" in
    hyprland) printf '%s\n' "$XDG_CONFIG_HOME/hypr" ;;
    mangowm) printf '%s\n' "$XDG_CONFIG_HOME/mango" ;;
    sway) printf '%s\n' "$XDG_CONFIG_HOME/sway" "$HOME/.sway" ;;
    i3) printf '%s\n' "$XDG_CONFIG_HOME/i3" "$HOME/.i3" ;;
    openbox) printf '%s\n' "$XDG_CONFIG_HOME/openbox" ;;
    *) fail "Unknown window manager: $1" ;;
  esac
}

all_config_dirs() {
  local wm
  for wm in hyprland mangowm sway i3 openbox; do
    config_dirs "$wm"
  done
}

list_profiles() {
  printf '%s\n' hyprland mangowm sway i3 openbox
}

status_profile() {
  local wm="$1" path found=0
  while IFS= read -r path; do
    if [[ -e "$path" || -L "$path" ]]; then
      printf '%-10s %s\n' "$wm" "$path"
      found=1
    fi
  done < <(config_dirs "$wm")
  (( found == 1 )) || printf '%-10s %s\n' "$wm" "no user config found"
}

seed_profile() {
  local wm="$1" source target
  case "$wm" in
    hyprland)
      target="$XDG_CONFIG_HOME/hypr/hyprland.conf"
      if [[ -e "$target" || -L "$target" ]]; then
        info "Hyprland config already exists; left unchanged: $target"
      else
        info "Hyprland creates an example config on first launch; no file copied."
      fi
      ;;
    mangowm)
      source="$(system_file /etc/mango/config.conf)"
      target="$XDG_CONFIG_HOME/mango/config.conf"
      ;;
    sway)
      source="$(system_file /etc/sway/config)"
      target="$XDG_CONFIG_HOME/sway/config"
      ;;
    i3)
      source="$(system_file /etc/i3/config)"
      [[ -f "$source" ]] || source="$(system_file /etc/xdg/i3/config)"
      target="$XDG_CONFIG_HOME/i3/config"
      ;;
    openbox)
      source="$(system_file /etc/xdg/openbox)"
      target="$XDG_CONFIG_HOME/openbox"
      if [[ -e "$target" || -L "$target" ]]; then
        info "Openbox config directory already exists; left unchanged: $target"
        return 0
      fi
      [[ -d "$source" ]] || fail "Upstream Openbox defaults not found: $source"
      mkdir -p "$(dirname "$target")"
      cp -a -- "$source" "$target"
      info "Seeded Openbox defaults into $target"
      return 0
      ;;
    *) fail "Unknown window manager: $wm" ;;
  esac

  if [[ -e "$target" || -L "$target" ]]; then
    info "$wm config already exists; left unchanged: $target"
    return 0
  fi
  [[ -f "$source" ]] || fail "Upstream default config not found: $source"
  mkdir -p "$(dirname "$target")"
  cp -p -- "$source" "$target"
  info "Seeded $wm defaults into $target"
}

backup_configs() {
  local -a existing=()
  local path rel stamp archive
  while IFS= read -r path; do
    if [[ -d "$path" || -f "$path" || -L "$path" ]]; then
      rel="${path#"$HOME"/}"
      [[ "$rel" != "$path" && -n "$rel" ]] || fail "Refusing to back up path outside HOME: $path"
      existing+=("$rel")
    fi
  done < <(all_config_dirs)

  (("${#existing[@]}" > 0)) || fail "No window-manager configuration directories found to back up"
  mkdir -p "$BACKUP_ROOT"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  archive="$BACKUP_ROOT/wm-config-$stamp-$$.tar.gz"
  tar -czf "$archive" -C "$HOME" -- "${existing[@]}"
  chmod 600 "$archive"
  info "Backup created: $archive"
}

validate_archive() {
  local archive="$1" entry allowed
  while IFS= read -r entry; do
    entry="${entry%/}"
    [[ -n "$entry" ]] || continue
    case "$entry" in
      /*|..|../*|*/../*|*/..) fail "Unsafe path in backup archive: $entry" ;;
    esac
    allowed=0
    while IFS= read -r path; do
      path="${path#"$HOME"/}"
      if [[ "$entry" == "$path" || "$entry" == "$path/"* ]]; then
        allowed=1
        break
      fi
    done < <(all_config_dirs)
    (( allowed == 1 )) || fail "Unexpected path in backup archive: $entry"
  done < <(tar -tzf "$archive")
}

restore_backup() {
  local requested="$1" archive entry rel path found_current=0
  [[ -f "$requested" ]] || fail "Backup archive not found: $requested"
  archive="$(realpath -e -- "$requested")"
  local backup_real
  backup_real="$(realpath -e -- "$BACKUP_ROOT")"
  [[ "$archive" == "$backup_real/"* ]] || fail "Restore accepts only backups created in: $BACKUP_ROOT"
  validate_archive "$archive"

  while IFS= read -r path; do
    if [[ -e "$path" || -L "$path" ]]; then
      found_current=1
      break
    fi
  done < <(all_config_dirs)

  if (( found_current == 1 )); then
    info "Creating a safety backup before restore"
    backup_configs
  else
    info "No current WM configs found; safety backup skipped"
  fi

  while IFS= read -r entry; do
    entry="${entry%/}"
    [[ -n "$entry" ]] || continue
    rel="$HOME/$entry"
    case "$entry" in
      .config/hypr|.config/mango|.config/sway|.sway|.config/i3|.i3|.config/openbox)
        rm -rf -- "$rel"
        ;;
      *) fail "Refusing to remove unexpected path: $rel" ;;
    esac
  done < <(tar -tzf "$archive" | awk -F/ '$1 == ".sway" { print ".sway"; next } $1 == ".i3" { print ".i3"; next } $1 == ".config" && NF >= 2 { print $1 "/" $2 }' | sort -u)

  tar -xzf "$archive" -C "$HOME" --no-same-owner
  info "Backup restored: $archive"
}

usage() {
  cat <<'USAGE'
Usage:
  wm-config.sh list
  wm-config.sh status
  wm-config.sh seed <hyprland|mangowm|sway|i3|openbox>
  wm-config.sh backup
  wm-config.sh restore <backup-archive>

Commands:
  list       Show supported upstream window managers.
  status     Show detected user configuration paths.
  seed       Copy upstream defaults only when the target is absent.
  backup     Archive all existing supported WM configuration paths.
  restore    Restore a backup created by this tool; current files are backed up first.
USAGE
}

command="${1:-}"
case "$command" in
  list)
    list_profiles
    ;;
  status)
    local_wm=""
    for local_wm in hyprland mangowm sway i3 openbox; do
      status_profile "$local_wm"
    done
    ;;
  seed)
    [[ $# -eq 2 ]] || fail "seed requires one window manager"
    seed_profile "$2"
    ;;
  backup)
    [[ $# -eq 1 ]] || fail "backup takes no arguments"
    backup_configs
    ;;
  restore)
    [[ $# -eq 2 ]] || fail "restore requires a backup archive"
    restore_backup "$2"
    ;;
  -h|--help|help|"")
    usage
    ;;
  *)
    usage >&2
    fail "Unknown command: $command"
    ;;
esac
