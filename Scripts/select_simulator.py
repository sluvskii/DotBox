#!/usr/bin/env python3
"""Pick an available iPhone simulator and print it in GITHUB_OUTPUT format.

Prints:
    udid=<device udid>
    name=<device name>
    runtime=<runtime identifier>
"""

import json
import re
import subprocess
import sys

PREFERRED = [
    "iPhone 16 Pro",
    "iPhone 16",
    "iPhone 15 Pro",
    "iPhone 15",
    "iPhone 17 Pro",
    "iPhone 17",
]


def runtime_version(identifier):
    match = re.search(r"iOS[-.](\d+)[-.](\d+)", identifier)
    if not match:
        return (0, 0)
    return (int(match.group(1)), int(match.group(2)))


def main():
    raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "--json"], text=True)
    data = json.loads(raw)

    candidates = []
    for runtime, devices in data.get("devices", {}).items():
        if "iOS" not in runtime:
            continue
        version = runtime_version(runtime)
        if version < (18, 0):
            continue
        for device in devices:
            if not device.get("isAvailable", False):
                continue
            name = device.get("name", "")
            if "iPhone" not in name:
                continue
            candidates.append((version, name, device["udid"], runtime))

    if not candidates:
        sys.stderr.write("No available iPhone simulator with iOS 18+ found.\n")
        sys.stderr.write(raw)
        return 1

    def rank(entry):
        version, name, _udid, _runtime = entry
        preference = PREFERRED.index(name) if name in PREFERRED else len(PREFERRED)
        # Newest runtime first, then the preferred device order, then name.
        return (-version[0], -version[1], preference, name)

    candidates.sort(key=rank)
    version, name, udid, runtime = candidates[0]
    print("udid={}".format(udid))
    print("name={}".format(name))
    print("runtime={}".format(runtime))
    sys.stderr.write("Selected simulator: {} ({}) {}\n".format(name, runtime, udid))
    return 0


if __name__ == "__main__":
    sys.exit(main())
