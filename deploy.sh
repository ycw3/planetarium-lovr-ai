#!/bin/sh
# Copy the app to a Quest connected over USB (or adb wireless) and start it.
set -e
cd "$(dirname "$0")"
adb push --sync main.lua conf.lua src data /sdcard/Android/data/org.lovr.app/files/
adb shell am start -S org.lovr.app/org.lovr.app.Activity
