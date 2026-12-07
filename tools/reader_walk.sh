#!/bin/bash
# Walk-through of the Bible reader on a running emulator (three_d.yml, which=reader).
# Prints each screenshot as base64 between SHOT_BEGIN and SHOT_END lines.
tapnode() {
  adb shell uiautomator dump /sdcard/u.xml >/dev/null
  adb pull /sdcard/u.xml u.xml >/dev/null
  python3 tools/ui_tap.py u.xml "$1"
}
shot() {
  adb exec-out screencap -p > "$1.png"
  python3 -c "from PIL import Image; im=Image.open('$1.png').convert('RGB'); im.thumbnail((700,700)); im.save('$1.jpg',quality=70)"
  echo "SHOT_BEGIN $1"; base64 -w 120 "$1.jpg"; echo "SHOT_END"
}
adb shell cmd statusbar collapse
shot a_prompt
tapnode "Download" || true
sleep 25
shot b_chapter
adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml u.xml >/dev/null
echo "---- labelled elements"; python3 tools/ui_tap.py u.xml NONE --list | head -40
SZ=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1); W=${SZ%x*}; H=${SZ#*x}
adb shell input tap $((W/2)) $((H*30/100))
sleep 2
shot c_selected
adb logcat -d > logcat.txt
adb shell pidof com.zdmgold.ruach || echo "APP NOT RUNNING"
grep -iE "FATAL|Fatal signal|Unhandled Exception|flutter.*(rror|xception)" logcat.txt | head -20 | cut -c1-300
echo "---- process death"
grep -iE "ruach.*(died|kill)|lowmemorykiller|lmkd|am_proc_died|am_crash|SIGSEGV|backtrace|tombstone|Out of memory|OOM" logcat.txt | head -30 | cut -c1-300
echo "---- last 40 lines"; tail -40 logcat.txt | cut -c1-260
