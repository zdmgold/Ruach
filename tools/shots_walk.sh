#!/bin/bash
# Store-screenshot walk (three_d.yml, which=shots). Each screenshot is printed
# as base64 between SHOT_BEGIN and SHOT_END (artifact downloads are blocked in
# the sandbox) and the labelled elements of the screen are listed.
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml u.xml >/dev/null; }
alive() { adb shell pidof com.zdmgold.ruach >/dev/null && echo "alive" || echo "APP NOT RUNNING"; }
snap() {
  adb exec-out screencap -p > "$1.png"
  python3 -c "from PIL import Image; im=Image.open('$1.png').convert('RGB'); im.thumbnail((600,1300)); im.save('$1.jpg',quality=72)"
  echo "SHOT_BEGIN $1"; base64 -w 120 "$1.jpg"; echo "SHOT_END"
  echo "== $1 $(alive)"; dump; python3 tools/ui_tap.py u.xml NONE --list | head -24
}
tap() { dump; python3 tools/ui_tap.py u.xml "$1" || echo "no $1"; }
adb shell cmd statusbar collapse
sleep 30
snap s01_before
tap "Start race"
sleep 30
snap s02_race
tap "Pause"
sleep 3
snap s02b_pause
tap "Resume"
sleep 2
SZ=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1); W=${SZ%x*}; H=${SZ#*x}
adb shell input tap $((W/2)) $((H*85/100)); sleep 2
snap s03_boost
sleep 60
snap s04_later
adb logcat -d > logcat.txt
grep -hE "RUACH_(LOAD|VERSE|CARS)" logcat.txt | cut -c1-200
echo "---- death evidence"
grep -iE "FATAL|Fatal signal|am_proc_died|am_crash|ruach.*(died|killed)|Process com.zdmgold.ruach|Out of memory|lowmemorykiller.*ruach|Force finishing" logcat.txt | head -20 | cut -c1-260
