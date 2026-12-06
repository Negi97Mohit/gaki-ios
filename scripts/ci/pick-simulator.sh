#!/usr/bin/env bash
# Prints a simulator UDID on stdout (empty + exit 0 if none found; never fails the job).
# Everything else goes to stderr so it shows in the log.
set -uo pipefail
SCHEME="${1:-GAKI}"

echo "== simctl runtimes ==" >&2;      xcrun simctl list runtimes >&2
echo "== simctl devices ==" >&2;       xcrun simctl list devices >&2
echo "== xcodebuild destinations ==" >&2
DEST="$(xcodebuild -project GAKI.xcodeproj -scheme "$SCHEME" -showdestinations 2>&1)"
echo "$DEST" >&2

# 1) a real iPhone simulator listed as a destination (skip placeholders)
UDID="$(echo "$DEST" | grep 'platform:iOS Simulator' | grep -v placeholder | grep 'name:iPhone' \
        | sed -E 's/.*id:([0-9A-Fa-f-]{36}).*/\1/' | head -n1)"
if [ -n "$UDID" ]; then echo "$UDID"; exit 0; fi

# 2) create one from the newest installed iOS runtime
RT="$(xcrun simctl list runtimes available | grep -E '^iOS' | sed -E 's/.* - (com\.apple[^ ]*)$/\1/' | tail -n1)"
DT="$(xcrun simctl list devicetypes | grep -E 'iPhone' | tail -n1 | sed -E 's/.*\((com\.apple[^)]*)\)$/\1/')"
echo "runtime=$RT devicetype=$DT" >&2
if [ -n "$RT" ] && [ -n "$DT" ]; then
  UDID="$(xcrun simctl create GAKI-CI "$DT" "$RT" 2>/dev/null)" && [ -n "$UDID" ] && { echo "$UDID"; exit 0; }
fi
echo "No simulator available" >&2
exit 0
