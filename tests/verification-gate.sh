#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/evidence"

cat > "$TMP/evidence/preset.json" <<'JSON'
{
  "schema_version": 1,
  "preset_id": "sway-demo",
  "tested_at": "2026-12-07T12:00:00Z",
  "tested_by": "acceptance-operator",
  "source_commit": "0123456789abcdef0123456789abcdef01234567",
  "iso_sha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  "qemu_version": "QEMU 10.1",
  "host_arch": "x86_64",
  "results": {
    "bios_live_boot": true,
    "uefi_live_boot": true,
    "install_completed": true,
    "login": true,
    "desktop": true,
    "keyboard": true,
    "mouse": true,
    "audio": true,
    "network": true,
    "reboot": true
  }
}
JSON
cat > "$TMP/catalog.json" <<'JSON'
{"presets":[{"id":"sway-demo","status":"verified","revision":"0123456789abcdef0123456789abcdef01234567","verification_evidence":"evidence/preset.json"}]}
JSON

python3 "$ROOT/scripts/validate-preset-evidence.py" "$TMP" "$TMP/catalog.json"

python3 - "$TMP/catalog.json" <<'PY'
import json
import pathlib
import sys
path = pathlib.Path(sys.argv[1])
data = json.loads(path.read_text())
data["presets"][0]["revision"] = "ffffffffffffffffffffffffffffffffffffffff"
path.write_text(json.dumps(data))
PY
if python3 "$ROOT/scripts/validate-preset-evidence.py" "$TMP" "$TMP/catalog.json" >/dev/null 2>&1; then
  printf 'Mismatched preset revision was unexpectedly accepted.\n' >&2
  exit 1
fi
python3 - "$TMP/catalog.json" <<'PY'
import json
import pathlib
import sys
path = pathlib.Path(sys.argv[1])
data = json.loads(path.read_text())
data["presets"][0]["revision"] = "0123456789abcdef0123456789abcdef01234567"
path.write_text(json.dumps(data))
PY

python3 - "$TMP/evidence/preset.json" <<'PY'
import json
import pathlib
import sys
path = pathlib.Path(sys.argv[1])
data = json.loads(path.read_text())
data["results"]["audio"] = False
path.write_text(json.dumps(data))
PY
if python3 "$ROOT/scripts/validate-preset-evidence.py" "$TMP" "$TMP/catalog.json" >/dev/null 2>&1; then
  printf 'Failed audio result was unexpectedly accepted.\n' >&2
  exit 1
fi

python3 - "$TMP/catalog.json" <<'PY'
import json
import pathlib
import sys
path = pathlib.Path(sys.argv[1])
data = json.loads(path.read_text())
data["presets"][0].pop("verification_evidence")
path.write_text(json.dumps(data))
PY
if python3 "$ROOT/scripts/validate-preset-evidence.py" "$TMP" "$TMP/catalog.json" >/dev/null 2>&1; then
  printf 'Missing evidence reference was unexpectedly accepted.\n' >&2
  exit 1
fi

printf 'Preset verification gate tests passed.\n'
