#!/usr/bin/env bash
# Prints an xcodebuild destination for an available iPhone simulator on the newest iOS runtime.
set -euo pipefail
udid=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
best = None
for runtime, items in devices.items():
    if ".iOS-" not in runtime:
        continue
    version = tuple(int(x) for x in runtime.split(".iOS-")[1].split("-") if x.isdigit())
    for d in items:
        if d.get("isAvailable", True) and d["name"].startswith("iPhone"):
            key = (version, d["name"])
            if best is None or key > best[0]:
                best = (key, d["udid"])
if best is None:
    sys.exit("No iPhone simulator available")
print(best[1])
')
echo "platform=iOS Simulator,id=${udid}"
