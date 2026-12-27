#!/bin/bash
# Makes pictures of the demo in screenshots/. Usage: tests/run_shots.sh [folder] [modes|things]
cd "$(dirname "$0")/.."; out=${1:-$PWD/screenshots}; mkdir -p "$out"
export LP_NUM_THREADS=${LP_NUM_THREADS:-1}
nice -n 15 timeout -k 2 ${T:-100} xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --xr-mode off \
  --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 72 --resolution 1280x720 --script tests/shots.gd -- --out="$out" --part="$2" > "$out/log.txt" 2>&1
grep -vE "OpenXR|project_settings.cpp|^$" "$out/log.txt"; rm -f "$out/log.txt"
