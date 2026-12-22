#!/bin/zsh
# Runs every test suite: the package tests on the Mac host, then app, UI and package tests on an iOS Simulator.
#
#   scripts/test.sh                                 # simulator named "iPhone 17 Pro"
#   SIMULATOR_NAME="iPhone 17" scripts/test.sh
#   SIMULATOR_UDID=<udid> scripts/test.sh
#
# The simulator is picked by UDID because `-destination 'name=iPhone 17 Pro'` resolves to the newest
# installed runtime (OS:latest), and that runtime may not have the device (docs/findings.md, item 7).
set -euo pipefail

repo="${0:A:h:h}"
cd "$repo"

name="${SIMULATOR_NAME:-iPhone 17 Pro}"
udid="${SIMULATOR_UDID:-}"
if [[ -z "$udid" ]]; then
  # Last match = newest runtime that has this device.
  udid="$(xcrun simctl list devices available | grep -E "^ +${name} \(" | tail -1 | grep -Eo '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}' || true)"
fi
if [[ -z "$udid" ]]; then
  echo "No available simulator named '$name'. Set SIMULATOR_NAME or SIMULATOR_UDID." >&2
  exit 1
fi

echo "== Package tests (macOS host, no simulator)"
swift test --package-path Packages/FleetPulseKit

echo "== App, UI and package tests on '$name' ($udid)"
rm -rf build/test.xcresult
xcodebuild test \
  -project FleetPulse.xcodeproj \
  -scheme FleetPulse \
  -destination "id=$udid" \
  -derivedDataPath build \
  -resultBundlePath build/test.xcresult
