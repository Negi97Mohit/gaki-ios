#!/usr/bin/env bash
# Prints the UDID of an iPhone simulator on stdout. Diagnostics go to stderr.
# Order: existing available iPhone on newest iOS runtime -> create one -> download runtime then create one.
set -euo pipefail

pick() {
  xcrun simctl list devices -j | python3 -c '
import json, sys, re
d = json.load(sys.stdin).get("devices", {})
def ver(k):
    m = re.search(r"iOS-(\d+)-(\d+)", k)
    return (int(m.group(1)), int(m.group(2))) if m else (0, 0)
for rt in sorted((k for k in d if "SimRuntime.iOS" in k), key=ver, reverse=True):
    for dev in d[rt]:
        if dev.get("name", "").startswith("iPhone") and dev.get("isAvailable", True):
            print(dev["udid"]); sys.exit(0)
sys.exit(1)
'
}

create() {
  local rt dt
  rt=$(xcrun simctl list runtimes available -j | python3 -c '
import json, sys, re
r = [x for x in json.load(sys.stdin)["runtimes"] if x.get("platform") == "iOS" and x.get("isAvailable", True)]
r.sort(key=lambda x: [int(p) for p in re.findall(r"\d+", x["version"])], reverse=True)
print(r[0]["identifier"] if r else "")')
  [ -n "$rt" ] || return 1
  dt=$(xcrun simctl list devicetypes -j | python3 -c '
import json, sys
t = [x for x in json.load(sys.stdin)["devicetypes"] if x["name"].startswith("iPhone")]
print(t[-1]["identifier"] if t else "")')
  [ -n "$dt" ] || return 1
  xcrun simctl create "GAKI-CI" "$dt" "$rt"
}

echo "== runtimes ==" >&2; xcrun simctl list runtimes >&2 || true

if udid=$(pick); then echo "$udid"; exit 0; fi
if udid=$(create); then echo "$udid"; exit 0; fi

echo "No iOS simulator runtime found; downloading..." >&2
xcodebuild -downloadPlatform iOS >&2
if udid=$(create); then echo "$udid"; exit 0; fi

echo "ERROR: could not obtain an iPhone simulator" >&2
exit 1
