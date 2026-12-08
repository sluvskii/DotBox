#!/usr/bin/env python3
"""Turn an xcodebuild log into a compact, API-readable failure report.

GitHub Actions log archives are not always reachable from a restricted
network, but job *annotations* are available through the REST API. This script
folds the interesting lines of one or more xcodebuild logs into a single
multi-line `::error::` annotation (plus the job summary), so a failed build can
be diagnosed without downloading the raw log.

Usage: report_diagnostics.py [--max-lines N] log [log ...]
"""

from __future__ import annotations

import os
import re
import sys

INTERESTING = (
    re.compile(r"\berror:"),
    re.compile(r"\bfatal error\b", re.IGNORECASE),
    re.compile(r"^Undefined symbols?", re.IGNORECASE),
    re.compile(r"ld: .*(not found|duplicate|undefined)", re.IGNORECASE),
    re.compile(r"^Testing failed:"),
    re.compile(r"^\s*\*\* (BUILD|TEST|ARCHIVE) FAILED \*\*"),
    re.compile(r"failed \(.*seconds\)$"),
    re.compile(r"XCTAssert\w* failed"),
    re.compile(r"^\s+Reason:"),
    re.compile(r"Failing tests:"),
    re.compile(r"^\s+-\[\w+ \w+\]$"),
    re.compile(r"does not have a process ID"),
    re.compile(r"Terminated due to", re.IGNORECASE),
    re.compile(r"\bcrash(ed|ing)?\b", re.IGNORECASE),
    re.compile(r"Lost connection", re.IGNORECASE),
    re.compile(r"jetsam", re.IGNORECASE),
    re.compile(r"Message from debugger"),
)

NOISE = (
    re.compile(r"^\s*note:"),
    re.compile(r"Details:.*The file .* couldn.t be opened"),
)

MAX_MESSAGE_CHARS = 60_000


def collect(paths: list[str], max_lines: int) -> list[str]:
    out: list[str] = []
    seen: set[str] = set()
    for path in paths:
        if not os.path.exists(path):
            continue
        with open(path, "r", errors="replace") as handle:
            for raw in handle:
                line = raw.rstrip()
                if not line.strip():
                    continue
                if any(pattern.search(line) for pattern in NOISE):
                    continue
                if not any(pattern.search(line) for pattern in INTERESTING):
                    continue
                key = line.strip()
                if key in seen:
                    continue
                seen.add(key)
                out.append(f"{os.path.basename(path)}: {line.strip()}")
                if len(out) >= max_lines:
                    return out
    return out


def escape(message: str) -> str:
    return message.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def main(argv: list[str]) -> int:
    args = argv[1:]
    max_lines = 120
    if args and args[0] == "--max-lines":
        max_lines = int(args[1])
        args = args[2:]
    if not args:
        print("usage: report_diagnostics.py [--max-lines N] log [log ...]")
        return 0

    lines = collect(args, max_lines)
    if not lines:
        print("No compiler or test errors found in the supplied logs.")
        return 0

    body = "\n".join(lines)
    if len(body) > MAX_MESSAGE_CHARS:
        body = body[:MAX_MESSAGE_CHARS] + "\n… truncated …"

    print(f"::error title=Build diagnostics ({len(lines)} lines)::{escape(body)}")

    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a") as handle:
            handle.write("## Build diagnostics\n\n```\n")
            handle.write(body)
            handle.write("\n```\n")

    # Plain copy in the step log as well.
    print(body)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
