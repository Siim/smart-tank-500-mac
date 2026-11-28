#!/bin/bash
# Regenerates the README images in docs/images/.
#
# Opens real app windows from a test build (it uses a throwaway queue name, so
# nothing is installed) and captures them. The first run may ask you to give
# your terminal Screen Recording permission.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/screenshots"
IMAGES="$ROOT/docs/images"
mkdir -p "$OUT" "$IMAGES"

swift "$ROOT/Tools/icon.swift" "$OUT/icon-1024.png"
sips -z 256 256 "$OUT/icon-1024.png" --out "$IMAGES/icon.png" >/dev/null
swiftc -D SELFTEST -swift-version 5 \
  "$ROOT/Sources/Setup.swift" "$ROOT/Sources/Views.swift" "$ROOT/Tests/main.swift" \
  -o "$OUT/selftest"

window_of() {
  swift -e "
import CoreGraphics
let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as! [[String: Any]]
for w in windows where (w[kCGWindowOwnerPID as String] as? Int) == $1 && (w[kCGWindowLayer as String] as? Int) == 0 {
    print(w[kCGWindowNumber as String]!)
    break
}" 2>/dev/null
}

for state in connected done; do
  for look in light dark; do
    "$OUT/selftest" --show "$state" "$look" "$OUT/icon-1024.png" &
    pid=$!
    window=""
    for _ in $(seq 1 40); do
      window="$(window_of "$pid")"
      [ -n "$window" ] && break
      sleep 0.25
    done
    sleep 1  # let the window finish drawing
    screencapture -x -l "$window" "$IMAGES/setup-$state-$look.png"
    kill "$pid"
    wait "$pid" 2>/dev/null || true
    echo "wrote docs/images/setup-$state-$look.png"
  done
done

qlmanage -t -s 1000 -o "$OUT" "$ROOT/Resources/Color test page.pdf" >/dev/null 2>&1
mv "$OUT/Color test page.pdf.png" "$IMAGES/test-page.png"
echo "wrote docs/images/test-page.png"
