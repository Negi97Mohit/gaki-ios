#!/usr/bin/env bash
# Prints the UDID of an available iPhone simulator (prefers newest "iPhone 1x/Pro"), creating nothing.
set -euo pipefail
xcrun simctl list devices available -j | python3 -c '
import json,sys
d=json.load(sys.stdin)["devices"]
runtimes=sorted([k for k in d if "iOS" in k], reverse=True)
for r in runtimes:
    phones=[x for x in d[r] if x["name"].startswith("iPhone") and x["isAvailable"]]
    if phones:
        print(phones[0]["udid"]); sys.exit(0)
sys.exit("no iPhone simulator found")
'
