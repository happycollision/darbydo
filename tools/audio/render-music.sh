#!/usr/bin/env bash
# Renders the web game's three tracker tunes to AAC files for the native apps.
#
# Track numbers follow LEVEL_TRACKS in src/audio/ChiptuneMusic.ts (LevelDef.music):
#   1 cabin_fever.xm, 2 chip_overture.xm, 3 augmented_emotions.xm.
# Each tune is rendered once through by ffmpeg's libopenmpt demuxer (libopenmpt
# plays a module once by default and stops at the song end, so there is no fade
# and no trailing silence); the native player loops the file, and every tune
# restarts at order 0, so looping the file matches the web game's repeat.
#
# The web game plays music through a GainNode at 0.5 (ChiptuneMusic.volume) and the
# sound effects at their own 0.35 master gain. The 0.5 is baked in here, so the files
# play at volume 1.0 next to the sound effects, as on the web. It also keeps the files
# from clipping: at full scale these tunes peak above 1.0.
#
# Usage, from anywhere: tools/audio/render-music.sh
set -euo pipefail
cd "$(dirname "$0")/../.."

MUSIC_GAIN=0.5
out=apple/Audio/music
mkdir -p "$out"

render() {
  local track=$1 module=$2
  ffmpeg -hide_banner -loglevel error -y \
    -sample_rate 44100 -layout stereo -i "public/music/$module" \
    -af "volume=$MUSIC_GAIN" \
    -c:a aac -b:a 128k -ar 44100 -ac 2 -movflags +faststart \
    "$out/track$track.m4a"
  printf '%s  %s  %ss  %s bytes\n' "track$track.m4a" "$module" \
    "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out/track$track.m4a")" \
    "$(stat -c %s "$out/track$track.m4a")"
}

render 1 cabin_fever.xm
render 2 chip_overture.xm
render 3 augmented_emotions.xm
