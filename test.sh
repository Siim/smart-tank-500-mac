#!/bin/bash
# Builds the test harness and runs it.
#
# It adds, checks and removes a throwaway print queue named ST500_AppSelfTest;
# your real printers are never touched. Run it from an administrator account
# (adding a print queue needs admin rights). Window renders go to build/test/.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$ROOT/build/test"
mkdir -p "$OUT"

swift "$ROOT/Tools/icon.swift" "$OUT/icon-1024.png"
swiftc -D SELFTEST -swift-version 5 \
  "$ROOT/Sources/Setup.swift" "$ROOT/Sources/Views.swift" "$ROOT/Tests/main.swift" \
  -o "$OUT/selftest"
"$OUT/selftest" "$ROOT/Resources/HP_Smart_Tank_500_Color.ppd" \
  "$ROOT/Resources/Color test page.pdf" "$OUT/icon-1024.png" "$OUT"
