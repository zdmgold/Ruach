#!/bin/bash
# Store-screenshot walk (three_d.yml, which=shots): saves full-size PNGs in shots/
# and prints the labelled elements on each screen so the next step can be chosen.
mkdir -p shots
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml u.xml >/dev/null; }
snap() { adb exec-out screencap -p > "shots/$1.png"; echo "snap $1"; dump; python3 tools/ui_tap.py u.xml NONE --list | head -30; }
tap() { dump; python3 tools/ui_tap.py u.xml "$1" || echo "no $1"; }
adb shell cmd statusbar collapse
sleep 45
snap 01_race
SZ=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1); W=${SZ%x*}; H=${SZ#*x}
adb shell input tap $((W/2)) $((H*85/100)); sleep 2
snap 02_race_boost
sleep 90
snap 03_after
