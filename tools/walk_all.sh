#!/bin/bash
# Full walk of every menu screen and the race controls (three_d.yml, which=walk).
# Prints SHOT_BEGIN/SHOT_END base64 per screen, the labelled elements, and
# "MISSING" for any expected element that is not on screen.
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml u.xml >/dev/null; }
alive() { adb shell pidof com.zdmgold.ruach >/dev/null && echo alive || echo "APP NOT RUNNING"; }
snap() {
  adb exec-out screencap -p > "$1.png"
  python3 -c "from PIL import Image; im=Image.open('$1.png').convert('RGB'); im.thumbnail((420,900)); im.save('$1.jpg',quality=65)"
  echo "SHOT_BEGIN $1"; base64 -w 120 "$1.jpg"; echo "SHOT_END"
  dump; echo "== $1 $(alive)"; python3 tools/ui_tap.py u.xml NONE --list | head -30
}
tap() { dump; python3 tools/ui_tap.py u.xml "$1" || echo "MISSING $1"; }
back() { adb shell input keyevent 4; sleep 2; }
adb shell cmd statusbar collapse
sleep 25
snap w00_home
for s in "Journey" "Quick Race" "Garage" "Time Trial" "Weekly Circuit" "Escape Run" "Elimination" "Verse library"; do
  tap "$s"; sleep 4; snap "w_$(echo $s | tr ' ' '_')"; back
done
tap "Settings"; sleep 3; snap w_settings_a
SZ=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1); W=${SZ%x*}; H=${SZ#*x}
for i in 1 2 3; do
  adb shell input swipe $((W/2)) $((H*75/100)) $((W/2)) $((H*25/100)) 300; sleep 2; snap "w_settings_$i"
done
dump; python3 tools/ui_tap.py u.xml NONE --list | grep -iE "remove ads|restore" && echo "FOUND PURCHASE ROW (should be absent)" || echo "no purchase rows: ok"
back; back
tap "Quick Race"; sleep 3; tap "Banks of the Nile"; sleep 4; snap w_intro
tap "Start race"; sleep 40; snap w_race1
tap "Pause"; sleep 2; snap w_paused; tap "Resume"; sleep 4; snap w_resumed
tap "Pause"; sleep 2; tap "Restart"; sleep 40; snap w_restarted
tap "Pause"; sleep 2; tap "Quit race"; sleep 2; snap w_quit_confirm
tap "Quit race"; sleep 5; snap w_after_quit
adb logcat -d > logcat.txt
echo "---- flutter errors"; grep -E "flutter" logcat.txt | grep -iE "exception|error|failed" | head -20 | cut -c1-300
echo "---- death evidence"; grep -iE "FATAL|Fatal signal|am_proc_died|am_crash" logcat.txt | head -10 | cut -c1-260
