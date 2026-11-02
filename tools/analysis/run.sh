#!/bin/sh
# Analyses your LidTap calibration without touching it: the data is copied to a temporary folder first.
#   tools/analysis/run.sh                 confusion matrix + gentle-tap test
#   tools/analysis/run.sh path/to/folder  use another folder holding a dataset.json
set -e
cd "$(dirname "$0")/../.."
SRC="${1:-$HOME/Library/Application Support/LidTap}"
[ -f "$SRC/dataset.json" ] || { echo "No dataset.json in $SRC. Calibrate LidTap first."; exit 1; }
OUT="$(mktemp -d)"
cp "$SRC/dataset.json" "$OUT/"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
CORE="LidTapApp/Sources/LidTap/Core/*.swift LidTapApp/Sources/LidTap/Actions/ZoneAction.swift"
for tool in confusion gentle-taps; do
  echo "== $tool"
  # shellcheck disable=SC2086
  swiftc -O -swift-version 5 -sdk "$SDK" -target arm64-apple-macos14.0 -framework IOKit $CORE \
    "tools/analysis/$tool/main.swift" -o "$OUT/$tool"
  "$OUT/$tool" "$OUT"
done
rm -rf "$OUT"
