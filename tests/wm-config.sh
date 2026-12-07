#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

export HOME="$TMP/home"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_STATE_HOME="$HOME/.local/state"
export RG_WM_SYSTEM_CONFIG_ROOT="$TMP/system"
mkdir -p "$HOME" "$RG_WM_SYSTEM_CONFIG_ROOT/etc/mango" "$RG_WM_SYSTEM_CONFIG_ROOT/etc/sway" "$RG_WM_SYSTEM_CONFIG_ROOT/etc/i3" "$RG_WM_SYSTEM_CONFIG_ROOT/etc/xdg/openbox"

printf 'mango-default\n' > "$RG_WM_SYSTEM_CONFIG_ROOT/etc/mango/config.conf"
printf 'sway-default\n' > "$RG_WM_SYSTEM_CONFIG_ROOT/etc/sway/config"
printf 'i3-default\n' > "$RG_WM_SYSTEM_CONFIG_ROOT/etc/i3/config"
printf 'openbox-rc\n' > "$RG_WM_SYSTEM_CONFIG_ROOT/etc/xdg/openbox/rc.xml"

SCRIPT="$ROOT/scripts/wm-config.sh"
WM_LIST="$(bash "$SCRIPT" list)"
grep -qx openbox <<< "$WM_LIST"
bash "$SCRIPT" seed hyprland
bash "$SCRIPT" seed mangowm
bash "$SCRIPT" seed sway
bash "$SCRIPT" seed i3
bash "$SCRIPT" seed openbox

[[ ! -e "$XDG_CONFIG_HOME/hypr/hyprland.conf" ]]
[[ "$(cat "$XDG_CONFIG_HOME/mango/config.conf")" == mango-default ]]
[[ "$(cat "$XDG_CONFIG_HOME/sway/config")" == sway-default ]]
[[ "$(cat "$XDG_CONFIG_HOME/i3/config")" == i3-default ]]
[[ "$(cat "$XDG_CONFIG_HOME/openbox/rc.xml")" == openbox-rc ]]

printf 'user-custom\n' > "$XDG_CONFIG_HOME/mango/config.conf"
bash "$SCRIPT" seed mangowm
[[ "$(cat "$XDG_CONFIG_HOME/mango/config.conf")" == user-custom ]]

mkdir -p "$HOME/.sway" "$HOME/.i3"
printf 'sway-legacy\n' > "$HOME/.sway/config"
printf 'i3-legacy\n' > "$HOME/.i3/config"

bash "$SCRIPT" backup > "$TMP/backup.log"
ARCHIVE="$(sed -n 's/^.*Backup created: //p' "$TMP/backup.log")"
[[ -f "$ARCHIVE" ]]

printf 'changed\n' > "$XDG_CONFIG_HOME/mango/config.conf"
rm -rf "$XDG_CONFIG_HOME/openbox" "$HOME/.sway" "$HOME/.i3"
bash "$SCRIPT" restore "$ARCHIVE"
[[ "$(cat "$XDG_CONFIG_HOME/mango/config.conf")" == user-custom ]]
[[ "$(cat "$XDG_CONFIG_HOME/openbox/rc.xml")" == openbox-rc ]]
[[ "$(cat "$HOME/.sway/config")" == sway-legacy ]]
[[ "$(cat "$HOME/.i3/config")" == i3-legacy ]]

if bash "$SCRIPT" restore "$TMP/not-a-backup.tar.gz" >/dev/null 2>&1; then
  printf 'Restore unexpectedly accepted a missing archive.\n' >&2
  exit 1
fi

rm -rf "$XDG_CONFIG_HOME" "$HOME/.sway" "$HOME/.i3"
bash "$SCRIPT" restore "$ARCHIVE"
[[ "$(cat "$XDG_CONFIG_HOME/mango/config.conf")" == user-custom ]]
[[ "$(cat "$HOME/.sway/config")" == sway-legacy ]]
[[ "$(cat "$HOME/.i3/config")" == i3-legacy ]]

printf 'Window-manager config tests passed.\n'
