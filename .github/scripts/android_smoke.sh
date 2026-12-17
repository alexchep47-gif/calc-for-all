#!/usr/bin/env bash
# Installe l'APK sur l'émulateur, lance l'application et échoue si elle plante.
set -uo pipefail
APK="$1"
PKG=com.calcforall.app
adb install -r "$APK" || exit 1
adb logcat -c
adb shell am start -W -n "$PKG/.MainActivity"
sleep 25
PID=$(adb shell pidof "$PKG" | tr -d '\r')
adb logcat -d > logcat.txt
adb shell screencap -p /sdcard/screen.png && adb pull /sdcard/screen.png screen.png || true
if [ -z "$PID" ] || grep -E "FATAL EXCEPTION|UnsatisfiedLinkError|Fatal signal|Process: $PKG" logcat.txt; then
  echo "::error::L'application s'est arrêtée au lancement"
  grep -E -A40 "FATAL EXCEPTION|UnsatisfiedLinkError|Fatal signal" logcat.txt | head -150
  exit 1
fi
echo "Application lancée (pid $PID), aucun plantage dans logcat"
