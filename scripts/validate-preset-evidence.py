#!/usr/bin/env python3
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(sys.argv[1]).resolve()
CATALOG = pathlib.Path(sys.argv[2]).resolve()
REQUIRED_RESULTS = (
    "bios_live_boot",
    "uefi_live_boot",
    "install_completed",
    "login",
    "desktop",
    "keyboard",
    "mouse",
    "audio",
    "network",
    "reboot",
)


def fail(message):
    raise SystemExit(f"Preset verification gate: {message}")


catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
for preset in catalog.get("presets", []):
    if preset.get("status") != "verified":
        continue

    preset_id = preset.get("id", "<unknown>")
    evidence_ref = preset.get("verification_evidence")
    if not isinstance(evidence_ref, str) or not evidence_ref:
        fail(f"{preset_id} is verified but has no verification_evidence")

    evidence_path = (ROOT / evidence_ref).resolve()
    if not evidence_path.is_relative_to(ROOT):
        fail(f"{preset_id} evidence path escapes the repository")
    if not evidence_path.is_file():
        fail(f"{preset_id} evidence file does not exist: {evidence_ref}")

    try:
        evidence = json.loads(evidence_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"{preset_id} evidence is unreadable: {error}")

    if evidence.get("schema_version") != 1:
        fail(f"{preset_id} evidence has an unsupported schema_version")
    if evidence.get("preset_id") != preset_id:
        fail(f"{preset_id} evidence preset_id does not match")
    for field in ("tested_at", "tested_by", "qemu_version", "host_arch"):
        if not isinstance(evidence.get(field), str) or not evidence[field].strip():
            fail(f"{preset_id} evidence is missing {field}")
    catalog_revision = preset.get("revision")
    if not re.fullmatch(r"[0-9a-f]{40}", str(catalog_revision or "")):
        fail(f"{preset_id} must pin a 40-character catalog revision before verification")
    if evidence.get("source_commit") != catalog_revision:
        fail(f"{preset_id} evidence source_commit does not match the catalog revision")
    if not re.fullmatch(r"[0-9a-f]{64}", str(evidence.get("iso_sha256", ""))):
        fail(f"{preset_id} evidence requires a 64-character iso_sha256")

    results = evidence.get("results")
    if not isinstance(results, dict):
        fail(f"{preset_id} evidence has no results object")
    missing = [name for name in REQUIRED_RESULTS if results.get(name) is not True]
    if missing:
        fail(f"{preset_id} is not eligible for verified; failed or missing: {', '.join(missing)}")

print("Preset verification evidence gate passed.")
