#!/bin/sh
# Copy the app to a Quest connected over USB (or adb wireless) and start it.
# If adb is not on your PATH, say where it is: ADB=~/Downloads/platform-tools/adb ./deploy.sh
set -e
cd "$(dirname "$0")"
adb=${ADB:-adb}
files=/sdcard/Android/data/org.lovr.app/files

# "adb push" can fail to create folders here ("secure_mkdirs failed"), so create them first
"$adb" shell mkdir -p $(find src data -type d | sed "s|^|$files/|")
"$adb" push main.lua conf.lua src data "$files/"
"$adb" shell am start -S org.lovr.app/org.lovr.app.Activity
