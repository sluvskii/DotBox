#!/usr/bin/env python3
"""Export screenshot attachments from an .xcresult bundle.

Tries the modern `xcresulttool export attachments` first and falls back to the
legacy JSON walk used by older Xcode versions.

Usage:
    python3 Scripts/extract_screenshots.py TestResults.xcresult screenshots
"""

import json
import os
import re
import subprocess
import sys


def run(args):
    return subprocess.run(args, check=True, capture_output=True, text=True).stdout


def safe_name(name, fallback):
    name = (name or fallback).strip()
    name = re.sub(r"[^A-Za-z0-9._-]+", "-", name)
    return name or fallback


def try_modern(xcresult, out_dir):
    try:
        run([
            "xcrun", "xcresulttool", "export", "attachments",
            "--path", xcresult,
            "--output-path", out_dir,
        ])
    except Exception as error:  # noqa: BLE001 - any failure falls back to legacy
        sys.stderr.write("Modern export failed: {}\n".format(error))
        return False
    produced = [f for f in os.listdir(out_dir) if f.lower().endswith((".png", ".jpg", ".jpeg", ".heic"))]
    return bool(produced)


def legacy_get(xcresult, object_id=None):
    args = ["xcrun", "xcresulttool", "get", "--format", "json", "--path", xcresult, "--legacy"]
    if object_id:
        args += ["--id", object_id]
    return json.loads(run(args))


def value(node, key, default=None):
    item = node.get(key)
    if item is None:
        return default
    if isinstance(item, dict) and "_value" in item:
        return item["_value"]
    return item


def values(node, key):
    item = node.get(key)
    if isinstance(item, dict):
        return item.get("_values", [])
    return []


def collect_summary_ids(node, found):
    summary = node.get("summaryRef")
    if isinstance(summary, dict):
        ref = value(summary, "id")
        if ref:
            found.append(ref)
    for child in values(node, "subtests"):
        collect_summary_ids(child, found)
    for child in values(node, "tests"):
        collect_summary_ids(child, found)
    for child in values(node, "testableSummaries"):
        collect_summary_ids(child, found)
    for child in values(node, "summaries"):
        collect_summary_ids(child, found)


def collect_attachments(node, found):
    for attachment in values(node, "attachments"):
        payload = attachment.get("payloadRef")
        if not isinstance(payload, dict):
            continue
        payload_id = value(payload, "id")
        if not payload_id:
            continue
        found.append((value(attachment, "name") or value(attachment, "filename"), payload_id))
    for activity in values(node, "activitySummaries"):
        collect_attachments(activity, found)
    for activity in values(node, "subactivities"):
        collect_attachments(activity, found)
    for test in values(node, "tests"):
        collect_attachments(test, found)


def try_legacy(xcresult, out_dir):
    root = legacy_get(xcresult)
    tests_refs = []
    for action in values(root, "actions"):
        result = action.get("actionResult") or {}
        tests_ref = result.get("testsRef")
        if isinstance(tests_ref, dict):
            ref = value(tests_ref, "id")
            if ref:
                tests_refs.append(ref)

    summary_ids = []
    for ref in tests_refs:
        tests = legacy_get(xcresult, ref)
        collect_summary_ids(tests, summary_ids)

    exported = 0
    for index, summary_id in enumerate(summary_ids):
        summary = legacy_get(xcresult, summary_id)
        attachments = []
        collect_attachments(summary, attachments)
        for position, (name, payload_id) in enumerate(attachments):
            filename = safe_name(name, "attachment-{}-{}".format(index, position))
            if not filename.lower().endswith((".png", ".jpg", ".jpeg", ".heic")):
                filename += ".png"
            target = os.path.join(out_dir, filename)
            try:
                run([
                    "xcrun", "xcresulttool", "export",
                    "--type", "file",
                    "--path", xcresult,
                    "--id", payload_id,
                    "--output-path", target,
                    "--legacy",
                ])
                exported += 1
            except Exception as error:  # noqa: BLE001
                sys.stderr.write("Could not export {}: {}\n".format(filename, error))
    return exported > 0


def main():
    if len(sys.argv) < 3:
        sys.stderr.write(__doc__)
        return 2
    xcresult, out_dir = sys.argv[1], sys.argv[2]
    if not os.path.exists(xcresult):
        sys.stderr.write("No result bundle at {}\n".format(xcresult))
        return 1
    os.makedirs(out_dir, exist_ok=True)

    if try_modern(xcresult, out_dir):
        print("Exported screenshots with the modern xcresulttool API.")
        return 0
    if try_legacy(xcresult, out_dir):
        print("Exported screenshots with the legacy xcresulttool API.")
        return 0

    sys.stderr.write("No screenshots found in {}\n".format(xcresult))
    return 0


if __name__ == "__main__":
    sys.exit(main())
