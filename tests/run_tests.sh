#!/bin/bash
# Runs all tests. Usage: tests/run_tests.sh [logic|pictures]
cd "$(dirname "$0")/.."; bad=0
[ -d .godot ] || nice -n 15 godot --headless --path . --import > /dev/null 2>&1
show() { grep -E '^(ok|FAIL|DONE|INFO)|ERROR|   at:' "$1" | grep -v project_settings.cpp | awk '!s[$0]++'; grep -q "bad=0" "$1" || bad=1; }
log=$(mktemp)
if [ "$1" != pictures ]; then
  nice -n 15 timeout -k 2 ${T:-170} godot --headless --path . --xr-mode off --fixed-fps 72 --script tests/test_logic.gd > "$log" 2>&1; show "$log"
fi
if [ "$1" != logic ]; then
  export LP_NUM_THREADS=${LP_NUM_THREADS:-1}
  nice -n 15 timeout -k 2 ${T:-170} xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --xr-mode off --rendering-driver opengl3 --audio-driver Dummy \
    --resolution 480x270 --script tests/test_pictures.gd > "$log" 2>&1; show "$log"
fi
rm -f "$log"; [ $bad = 0 ] && echo "ALL GOOD" || echo "SOMETHING FAILED"; exit $bad
