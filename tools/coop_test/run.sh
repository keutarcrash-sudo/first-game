#!/usr/bin/env bash
# Exports the game for the Web (threads off), serves it, starts the signaling
# server and runs the 3-browser Playwright scenario.
# Usage: GODOT=/path/to/godot OUT=/some/dir tools/coop_test/run.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GODOT="${GODOT:-godot}"
OUT="${OUT:-${TMPDIR:-/tmp}/coop-web}"
mkdir -p "$OUT"
PIDS=()
cleanup() {
  rm -f "$REPO/export_presets.cfg"
  for p in "${PIDS[@]:-}"; do [ -n "$p" ] && kill "$p" 2>/dev/null || true; done
}
trap cleanup EXIT
cp "$HERE/export_presets.cfg" "$REPO/export_presets.cfg"
"$GODOT" --headless --path "$REPO" --export-release "Web" "$OUT/index.html"
rm -f "$REPO/export_presets.cfg"
(cd "$REPO/tools/signaling" && PORT=8787 node server.js) & PIDS+=($!)
(cd "$OUT" && python3 -m http.server 8080 >/dev/null 2>&1) & PIDS+=($!)
sleep 2
EVIDENCE="$REPO/production/qa/evidence" BASE_URL="http://localhost:8080/index.html" node "$HERE/three_browsers.js"
