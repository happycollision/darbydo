#!/usr/bin/env bash
# Renders every sound effect recipe in tools/audio/sfx-recipes.ts to
# apple/Audio/sfx/<name>.wav (mono, 44.1 kHz, 16-bit) by running the recipes in
# Chrome with an OfflineAudioContext, then checks the files. Rerun it whenever a
# recipe changes. The noise bursts are random, so effects that use noise come out
# slightly different on every run.
#
# Needs bun (to bundle the recipes), agent-browser (Chrome) and python3.
#
# Usage, from anywhere: tools/audio/render-sfx.sh
set -euo pipefail
cd "$(dirname "$0")/../.."

export AGENT_BROWSER_SESSION=render-sfx
work=$(mktemp -d)
cleanup() {
  agent-browser close >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

bun build tools/audio/render-sfx.browser.js --format=iife --outfile="$work/render.js" >/dev/null
agent-browser open about:blank >/dev/null
agent-browser eval --stdin <"$work/render.js" >/dev/null
echo 'renderAllSfx()' | agent-browser eval --stdin >"$work/sfx.json"
python3 -I tools/audio/write-sfx.py "$work/sfx.json"
