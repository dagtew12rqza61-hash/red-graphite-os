#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE_SCRIPT="${RG_PROFILE_SELECT:-$ROOT/scripts/profile-select.sh}"
CATALOG="$ROOT/profiles/window-managers/catalog.json"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { printf '%s\n' "$*" >&2; exit 1; }
run_root() {
  if (( EUID == 0 )); then "$@"; else sudo "$@"; fi
}

command -v zenity >/dev/null 2>&1 || fail "zenity is required. Install it in the live ISO."
command -v sudo >/dev/null 2>&1 || fail "sudo is required."
[[ -f "$PROFILE_SCRIPT" ]] || fail "Profile backend not found: $PROFILE_SCRIPT"
sudo -v || fail "Administrator authentication failed."

zenity --info --title="RED GRAPHITE OS" --width=560 --text="Welcome to RED GRAPHITE OS setup.\n\nChoose exactly one stock desktop environment or one window manager. The installer will show the package list before installation. Existing WM settings are backed up before applying a preset."

TYPE="$(zenity --list --radiolist --title="Installation type" --text="Choose one environment type:" --width=650 --height=300 --column="Select" --column="ID" --column="Type" TRUE de "Desktop environment (stock)" FALSE wm "Window manager (Vanilla / verified preset)" --print-column=2)" || exit 0

if [[ "$TYPE" == de ]]; then
  PROFILE="$(zenity --list --radiolist --title="Desktop environment" --text="Choose exactly one standard DE. RED GRAPHITE will not apply themes, panels, extensions or customizations." --width=700 --height=420 --column="Select" --column="ID" --column="Desktop environment" TRUE kde-plasma "KDE Plasma" FALSE gnome "GNOME" FALSE xfce "XFCE" FALSE lxqt "LXQt" FALSE cinnamon "Cinnamon" FALSE mate "MATE" --print-column=2)" || exit 0
else
  WM="$(zenity --list --radiolist --title="Window manager" --text="Choose one window manager:" --width=700 --height=420 --column="Select" --column="ID" --column="Window manager" TRUE hyprland "Hyprland (Wayland)" FALSE mangowm "MangoWM (Wayland)" FALSE sway "Sway (Wayland)" FALSE i3 "i3 (X11)" FALSE openbox "Openbox (X11)" --print-column=2)" || exit 0
  python3 - "$CATALOG" "$WM" >"$TMP/presets.tsv" <<'PY'
import json, pathlib, sys
data=json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
items=[x for x in data["presets"] if x.get("wm")==sys.argv[2] and x.get("status") in {"vanilla","verified"} and x.get("package_manifest")]
for x in items:
    if x.get("status")=="verified" and not (x.get("config_source") and x.get("config_target")):
        continue
    label=x["name"] + (" [verified]" if x["status"]=="verified" else " [Vanilla]")
    print(x["id"] + "\t" + label)
PY
  MENU_ARGS=(--list --radiolist --title="Configuration preset" --text="Only Vanilla or audited and VM-verified presets can be installed. Unreviewed presets are not selectable." --width=760 --height=440 --column="Select" --column="Preset ID" --column="Configuration")
  first=1
  while IFS=$'\t' read -r preset_id label; do
    [[ -n "$preset_id" ]] || continue
    if (( first == 1 )); then MENU_ARGS+=(TRUE "$preset_id" "$label"); first=0; else MENU_ARGS+=(FALSE "$preset_id" "$label"); fi
  done < "$TMP/presets.tsv"
  (( first == 0 )) || fail "No installable preset exists for $WM"
  PROFILE="$(zenity "${MENU_ARGS[@]}" --print-column=2)" || exit 0
  TYPE=wm
fi

if ! run_root pacman -Syy --noconfirm >"$TMP/sync.log" 2>&1; then
  zenity --text-info --title="Repository sync failed" --filename="$TMP/sync.log" --width=760 --height=520
  exit 1
fi

PLAN="$TMP/plan"
if ! bash "$PROFILE_SCRIPT" plan "$TYPE" "$PROFILE" >"$PLAN" 2>&1; then
  zenity --error --title="Profile validation failed" --text="$(cat "$PLAN")" --width=700
  exit 1
fi
zenity --text-info --title="Review packages before installation" --filename="$PLAN" --width=820 --height=640

TARGET="$(zenity --entry --title="Target system" --text="Enter the mounted target root:" --entry-text="/mnt" --width=560)" || exit 0
[[ "$TARGET" == /* && -d "$TARGET" ]] || {
  zenity --error --title="Invalid target" --text="Target root must be an existing absolute directory."
  exit 1
}

if ! zenity --question --title="Confirm installation" --width=560 --text="Install $PROFILE into $TARGET?\n\nOnly the common base packages and the selected profile packages will be installed. Pacman will resolve required dependencies. Continue?"; then exit 0; fi

zenity --info --title="Installing packages" --text="Installation has started. Keep this window open until the operation completes."
if ! run_root bash "$PROFILE_SCRIPT" install "$TARGET" "$TYPE" "$PROFILE" >"$TMP/install.log" 2>&1; then
  zenity --text-info --title="Installation failed" --filename="$TMP/install.log" --width=820 --height=600
  exit 1
fi

USERNAME="$(zenity --entry --title="First user account" --text="Choose the username for the installed system:" --entry-text="user" --width=560)" || exit 0
if ! [[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*[$]?$ ]]; then
  zenity --error --title="Invalid username" --text="Use lowercase letters, digits, underscore or hyphen. The first character must be a letter or underscore."
  exit 1
fi

if ! run_root chroot "$TARGET" id "$USERNAME" >/dev/null 2>&1; then
  PASSWORD="$(zenity --password --title="Create user password")" || exit 0
  PASSWORD_CONFIRM="$(zenity --password --title="Confirm user password")" || exit 0
  if [[ "${#PASSWORD}" -lt 8 || "$PASSWORD" != "$PASSWORD_CONFIRM" ]]; then
    unset PASSWORD PASSWORD_CONFIRM
    zenity --error --title="Password error" --text="Passwords do not match or are shorter than 8 characters."
    exit 1
  fi
  if ! printf '%s\n' "$PASSWORD" | run_root bash "$PROFILE_SCRIPT" create-user "$TARGET" "$USERNAME" >"$TMP/user.log" 2>&1; then
    unset PASSWORD PASSWORD_CONFIRM
    zenity --text-info --title="User creation failed" --filename="$TMP/user.log" --width=760 --height=500
    exit 1
  fi
  unset PASSWORD PASSWORD_CONFIRM
else
  printf 'Existing user preserved: %s\n' "$USERNAME" >"$TMP/user.log"
fi

if [[ "$TYPE" == wm ]]; then
  if ! run_root bash "$PROFILE_SCRIPT" configure "$TARGET" wm "$PROFILE" "$USERNAME" >"$TMP/configure.log" 2>&1; then
    zenity --text-info --title="Configuration failed" --filename="$TMP/configure.log" --width=760 --height=520
    exit 1
  fi
else
  if ! run_root bash "$PROFILE_SCRIPT" configure "$TARGET" de "$PROFILE" >"$TMP/configure.log" 2>&1; then
    zenity --text-info --title="Configuration failed" --filename="$TMP/configure.log" --width=760 --height=520
    exit 1
  fi
fi

if ! run_root bash "$PROFILE_SCRIPT" check "$TARGET" "$TYPE" "$PROFILE" >"$TMP/check.log" 2>&1; then
  zenity --text-info --title="Session validation failed" --filename="$TMP/check.log" --width=760 --height=520
  exit 1
fi

zenity --info --title="Installation stage complete" --width=620 --text="Selected environment: $PROFILE\n\n$(cat "$TMP/configure.log")\n\n$(cat "$TMP/check.log")\n\nPackage and session metadata checks passed. Boot the installed system in QEMU/VirtualBox and manually test login, desktop, keyboard, mouse, network, audio and reboot before calling it verified."
