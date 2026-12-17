#!/usr/bin/env bash
# Vérifie que chaque architecture présente dans l'APK contient libflutter.so et libapp.so.
# Sinon Android installe l'APK mais l'application plante au lancement
# (ex. téléphone 32 bits recevant un APK dont seul arm64 contient Flutter).
set -euo pipefail
APK="$1"
LIST=$(unzip -Z1 "$APK" | grep '^lib/' || true)
ABIS=$(echo "$LIST" | cut -d/ -f2 | sort -u)
[ -n "$ABIS" ] || { echo "::error::Aucune bibliothèque native dans $APK"; exit 1; }
FAIL=0
for abi in $ABIS; do
  for so in libflutter.so libapp.so; do
    if echo "$LIST" | grep -qx "lib/$abi/$so"; then
      echo "OK   $abi/$so"
    else
      echo "::error::$abi n'a pas $so : l'application planterait au lancement sur cette architecture"
      FAIL=1
    fi
  done
done
for abi in armeabi-v7a arm64-v8a; do
  echo "$ABIS" | grep -qx "$abi" || { echo "::error::architecture $abi absente"; FAIL=1; }
done
exit $FAIL
