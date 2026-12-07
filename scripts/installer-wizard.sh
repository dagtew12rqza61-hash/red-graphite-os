#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE_SCRIPT="${RG_PROFILE_SELECT:-$ROOT/scripts/profile-select.sh}"
CATALOG="$ROOT/profiles/window-managers/catalog.json"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { printf '%s\n' "$*" >&2; exit 1; }
command -v dialog >/dev/null 2>&1 || fail "dialog is required. Install it in the live ISO."
[[ -x "$(command -v dialog)" ]] || fail "dialog is not executable"
[[ -f "$PROFILE_SCRIPT" ]] || fail "Profile backend not found: $PROFILE_SCRIPT"
[[ "$EUID" -eq 0 ]] || fail "Run the installer as root: sudo rg-installer"

export DIALOGRC="${DIALOGRC:-}"
dialog --clear --backtitle "RED GRAPHITE OS Installer" --title "RED GRAPHITE OS" --msgbox "Welcome.\n\nChoose one stock desktop environment or one window manager. The installer will show the exact package selection before installing. Existing WM settings are backed up before configuration is applied." 12 76

dialog --clear --title "Installation type" --menu "Choose one environment type:" 15 72 6 \
  de "Desktop environment (stock)" \
  wm "Window manager (Vanilla / verified preset)" 2>"$TMP/type" || exit 0
TYPE="$(<"$TMP/type")"

if [[ "$TYPE" == de ]]; then
  dialog --clear --title "Desktop environment" --menu "Choose exactly one standard DE. No RED GRAPHITE themes or customizations will be applied." 19 76 8 \
    kde-plasma "KDE Plasma" \
    gnome "GNOME" \
    xfce "XFCE" \
    lxqt "LXQt" \
    cinnamon "Cinnamon" \
    mate "MATE" 2>"$TMP/profile" || exit 0
  PROFILE="$(<"$TMP/profile")"
else
  dialog --clear --title "Window manager" --menu "Choose one window manager:" 19 76 8 \
    hyprland "Hyprland (Wayland)" \
    mangowm "MangoWM (Wayland)" \
    sway "Sway (Wayland)" \
    i3 "i3 (X11)" \
    openbox "Openbox (X11)" 2>"$TMP/wm" || exit 0
  WM="$(<"$TMP/wm")"
  python3 - "$CATALOG" "$WM" >"$TMP/presets" <<'PY'
import json, pathlib, sys
data=json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
items=[x for x in data["presets"] if x.get("wm")==sys.argv[2] and x.get("status") in {"vanilla","verified"} and x.get("package_manifest")]
for x in items:
    if x.get("status")=="verified" and not (x.get("config_source") and x.get("config_target")):
        continue
    print(x["id"])
    print(x["name"] + (" [verified]" if x["status"]=="verified" else " [Vanilla]"))
PY
  mapfile -t PRESETS < "$TMP/presets"
  (("${#PRESETS[@]}" >= 2)) || fail "No installable preset exists for $WM"
  dialog --clear --title "Configuration preset" --menu "Only Vanilla or audited, VM-verified presets are selectable. Unreviewed presets are hidden." 18 78 8 "${PRESETS[@]}" 2>"$TMP/profile" || exit 0
  PROFILE="$(<"$TMP/profile")"
  TYPE=wm
fi

PLAN="$TMP/plan"
bash "$PROFILE_SCRIPT" plan "$TYPE" "$PROFILE" >"$PLAN" 2>&1 || {
  dialog --title "Profile validation failed" --textbox "$PLAN" 18 78
  exit 1
}
dialog --clear --title "Package review" --textbox "$PLAN" 24 82
if ! dialog --clear --title "Target system" --inputbox "Enter the mounted target root. Default: /mnt" 10 70 "/mnt" 2>"$TMP/target"; then exit 0; fi
TARGET="$(<"$TMP/target")"
[[ "$TARGET" == /* && -d "$TARGET" ]] || {
  dialog --title "Invalid target" --msgbox "Target root must be an existing absolute directory." 8 64
  exit 1
}

if ! dialog --clear --title "Confirm installation" --yesno "Install the selected profile into:\n$TARGET\n\nOnly the common base packages and the selected profile packages will be installed. Dependencies required by pacman will also be resolved. Continue?" 12 76; then exit 0; fi

if ! bash "$PROFILE_SCRIPT" install "$TARGET" "$TYPE" "$PROFILE" >"$TMP/install.log" 2>&1; then
  dialog --title "Installation failed" --textbox "$TMP/install.log" 22 82
  exit 1
fi
dialog --title "Packages installed" --msgbox "The selected package set was installed. Next: create or verify the first user account, configure the display manager and check the session." 9 72

if ! dialog --title "First user account" --inputbox "Choose the username for the installed system:" 10 72 "user" 2>"$TMP/user"; then exit 0; fi
USERNAME="$(<"$TMP/user")"
if ! [[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*[$]?$ ]]; then
  dialog --title "Invalid username" --msgbox "Use lowercase letters, digits, underscore or hyphen. The first character must be a letter or underscore." 9 76
  exit 1
fi
if ! chroot "$TARGET" id "$USERNAME" >/dev/null 2>&1; then
  if ! dialog --title "Create password" --insecure --passwordbox "Enter a password (minimum 8 characters):" 10 72 2>"$TMP/password1"; then exit 0; fi
  if ! dialog --title "Confirm password" --insecure --passwordbox "Enter the same password again:" 10 72 2>"$TMP/password2"; then exit 0; fi
  PASSWORD="$(<"$TMP/password1")"
  PASSWORD_CONFIRM="$(<"$TMP/password2")"
  if [[ "${#PASSWORD}" -lt 8 || "$PASSWORD" != "$PASSWORD_CONFIRM" ]]; then
    unset PASSWORD PASSWORD_CONFIRM
    dialog --title "Password error" --msgbox "Passwords do not match or are shorter than 8 characters." 8 68
    exit 1
  fi
  if ! printf '%s\n' "$PASSWORD" | bash "$PROFILE_SCRIPT" create-user "$TARGET" "$USERNAME" >"$TMP/user.log" 2>&1; then
    unset PASSWORD PASSWORD_CONFIRM
    dialog --title "User creation failed" --textbox "$TMP/user.log" 18 76
    exit 1
  fi
  unset PASSWORD PASSWORD_CONFIRM
else
  printf 'Existing user preserved: %s\n' "$USERNAME" >"$TMP/user.log"
fi

if [[ "$TYPE" == wm ]]; then
  if ! bash "$PROFILE_SCRIPT" configure "$TARGET" wm "$PROFILE" "$USERNAME" >"$TMP/configure.log" 2>&1; then
    dialog --title "Configuration failed" --textbox "$TMP/configure.log" 20 78
    exit 1
  fi
else
  if ! bash "$PROFILE_SCRIPT" configure "$TARGET" de "$PROFILE" >"$TMP/configure.log" 2>&1; then
    dialog --title "Configuration failed" --textbox "$TMP/configure.log" 20 78
    exit 1
  fi
fi

if ! bash "$PROFILE_SCRIPT" check "$TARGET" "$TYPE" "$PROFILE" >"$TMP/check.log" 2>&1; then
  dialog --title "Session validation failed" --textbox "$TMP/check.log" 18 78
  exit 1
fi
dialog --clear --title "Installation stage complete" --msgbox "Selected environment: $PROFILE\n\n$(cat "$TMP/configure.log")\n\n$(cat "$TMP/check.log")\n\nThis confirms package and session metadata only. Boot the installed system in QEMU/VirtualBox and manually test login, desktop, keyboard, mouse and reboot before calling it verified." 17 78
