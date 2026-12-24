#!/usr/bin/env bash
# Exports the game for the Web (threads off), serves it, starts the signaling
# server and runs a Playwright scenario (three_browsers by default, wave_together, between_waves, dictat or democrachie).
# Usage: GODOT=/path/to/godot OUT=/some/dir tools/coop_test/run.sh [scenario]
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GODOT="${GODOT:-godot}"
OUT="${OUT:-${TMPDIR:-/tmp}/coop-web}"
SCENARIO="${1:-three_browsers}"
if [ ! -f "$HERE/$SCENARIO.js" ]; then echo "Scénario inconnu : $SCENARIO" >&2; exit 1; fi
# between_waves needs the mode test shortcut F8 (kills the guest's hero: no enemy hurts a hero before wave 3):
# dictat needs F7 (enter a shop); democrachie runs like dictat. All three run on a debug export, kept apart in $OUT/debug so the release export of the other scenarios stays.
EXPORT_FLAG="--export-release"
if [ "$SCENARIO" = "between_waves" ] || [ "$SCENARIO" = "dictat" ] || [ "$SCENARIO" = "democrachie" ]; then EXPORT_FLAG="--export-debug"; OUT="$OUT/debug"; fi
mkdir -p "$OUT"
PIDS=()
ROOT_PRESET="$REPO/export_presets.cfg"
# Never touch a preset the user keeps at the root: stop instead of moving it around.
if [ -e "$ROOT_PRESET" ]; then
  echo "export_presets.cfg existe déjà à la racine : test arrêté pour ne pas y toucher." >&2
  exit 1
fi
COPIED=0
NET_JSON="$REPO/assets/data/net.json"
NET_BACKUP="$OUT/net.json.orig"
NET_SWAPPED=0
cleanup() {
  # Put the committed signaling URL back.
  if [ "$NET_SWAPPED" = 1 ]; then cp "$NET_BACKUP" "$NET_JSON"; fi
  # Remove only the copy this script made.
  if [ "$COPIED" = 1 ]; then rm -f "$ROOT_PRESET"; fi
  for p in "${PIDS[@]:-}"; do [ -n "$p" ] && kill "$p" 2>/dev/null || true; done
}
trap cleanup EXIT
cp "$HERE/export_presets.cfg" "$ROOT_PRESET"
COPIED=1
# The export must talk to the local signaling server (restored by the trap on exit).
cp "$NET_JSON" "$NET_BACKUP"
NET_SWAPPED=1
sed -i -E 's#("signaling_url"[[:space:]]*:[[:space:]]*")[^"]*(")#\1ws://localhost:8787\2#' "$NET_JSON"
# SKIP_EXPORT=1 reuses the export already in $OUT (quicker when only the scenario changes).
if [ "${SKIP_EXPORT:-0}" != 1 ]; then
  "$GODOT" --headless --path "$REPO" $EXPORT_FLAG "Web" "$OUT/index.html"
fi
cp "$NET_BACKUP" "$NET_JSON"
NET_SWAPPED=0
(cd "$REPO/tools/signaling" && PORT=8787 exec node server.js) & PIDS+=($!)
(cd "$OUT" && exec python3 -m http.server 8080 >/dev/null 2>&1) & PIDS+=($!)
sleep 2
EVIDENCE="$REPO/production/qa/evidence" BASE_URL="http://localhost:8080/index.html" node "$HERE/$SCENARIO.js"
