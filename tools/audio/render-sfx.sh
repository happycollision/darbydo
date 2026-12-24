#!/usr/bin/env bash
# Renders every sound effect recipe in src/audio/Sfx.ts to apple/Audio/sfx/<name>.wav
# (mono, 44.1 kHz, 16-bit) by running the real recipes in Chrome with an
# OfflineAudioContext, then checks the files. Rerun it whenever a recipe changes.
#
# Needs bun (for the Vite dev server), agent-browser (Chrome) and python3.
#
# Usage, from anywhere:
#   tools/audio/render-sfx.sh              starts a private Vite dev server for the run
#   tools/audio/render-sfx.sh <dev-url>    uses a dev server that is already running
set -euo pipefail
cd "$(dirname "$0")/../.."

url=${1:-}
server_pid=
cleanup() {
  agent-browser close >/dev/null 2>&1 || true
  if [[ -n $server_pid ]]; then kill "$server_pid" 2>/dev/null || true; fi
  rm -f "${json:-}"
}
trap cleanup EXIT

if [[ -z $url ]]; then
  port=5199
  url="http://localhost:$port/"
  bunx vite --port "$port" --strictPort >/tmp/render-sfx-vite.log 2>&1 &
  server_pid=$!
  for _ in $(seq 1 100); do
    curl -fs "$url" >/dev/null 2>&1 && break
    sleep 0.2
  done
  curl -fs "$url" >/dev/null || { echo "Vite did not start; see /tmp/render-sfx-vite.log" >&2; exit 1; }
fi

export AGENT_BROWSER_SESSION=render-sfx
json=$(mktemp)
agent-browser open "$url" >/dev/null
agent-browser eval --stdin <tools/audio/render-sfx.browser.js >"$json"
python3 -I tools/audio/write-sfx.py "$json"
