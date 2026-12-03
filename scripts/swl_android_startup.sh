#!/usr/bin/env bash
set -euo pipefail

mode=$1
baseline=$2
out=$3
candidate=${4:-}
compatible_baseline=${5:-}
package=com.softballworld.lineup.softball_world_lineup
activity="$package/.MainActivity"
mkdir -p "$out"

probe() {
  local name=$1 result=1
  adb logcat -c
  adb shell am force-stop "$package"
  adb shell am start -W -n "$activity" > "$out/$name-start.txt" 2>&1 || true
  for i in $(seq 1 12); do
    if adb shell uiautomator dump /sdcard/swl-startup.xml >/dev/null 2>&1 &&
       adb shell cat /sdcard/swl-startup.xml > "$out/$name-ui.xml" &&
       grep -q 'ENTRAR AL TERRENO' "$out/$name-ui.xml"; then
      result=0
      break
    fi
    adb shell pidof "$package" >/dev/null || break
    sleep 2
  done
  if [[ $result == 0 ]]; then
    sleep 2
    adb shell pidof "$package" >/dev/null || result=1
  fi
  adb logcat -d -v threadtime > "$out/$name-logcat.txt"
  adb logcat -b crash -d -v threadtime > "$out/$name-crash.txt"
  adb exec-out screencap -p > "$out/$name.png"
  printf '%s welcome=%s\n' "$name" "$((1-result))" | tee -a "$out/results.txt"
  return "$result"
}

# Every uninstall in this script is confined to a disposable CI emulator.
adb shell input keyevent 82
adb install "$baseline" > "$out/baseline-install.txt"
if [[ $mode == reproduce ]]; then
  probe baseline || true
  exit 0
fi
adb uninstall "$package" >/dev/null
apkanalyzer=$(find "$ANDROID_HOME/cmdline-tools" -name apkanalyzer -type f | sort -V | tail -1)
apksigner=$(find "$ANDROID_HOME/build-tools" -name apksigner -type f | sort -V | tail -1)
for kind in baseline candidate; do
  apk=$baseline
  if [[ $kind == candidate ]]; then apk=$candidate; fi
  "$apkanalyzer" manifest print "$apk" > "$out/$kind-manifest.xml"
  if [[ $mode == verify-persistent ]]; then
    "$apkanalyzer" manifest version-code "$apk" > "$out/$kind-version-code.txt"
  fi
  "$apksigner" verify --print-certs "$apk" > "$out/$kind-certificates.txt"
  grep -Fq 'ca-app-pub-3940256099942544~3347511713' "$out/$kind-manifest.xml"
done

if [[ $mode == verify-persistent ]]; then
  baseline_version=$(cat "$out/baseline-version-code.txt")
  candidate_version=$(cat "$out/candidate-version-code.txt")
  if [[ ! $baseline_version =~ ^[0-9]+$ || ! $candidate_version =~ ^[0-9]+$ ]] ||
     (( candidate_version <= baseline_version )); then
    echo 'La APK candidata debe incrementar el versionCode de V5.8.' >&2
    exit 1
  fi
fi

baseline_cert=$(awk '/certificate SHA-256 digest:/ {print tolower($NF)}' "$out/baseline-certificates.txt" | sort -u)
candidate_cert=$(awk '/certificate SHA-256 digest:/ {print tolower($NF)}' "$out/candidate-certificates.txt" | sort -u)
if [[ "$baseline_cert" == "$candidate_cert" ]]; then
  printf 'original_signature_compatible=yes\n' > "$out/signature-compatibility.txt"
  compatible_baseline=$baseline
else
  printf 'original_signature_compatible=no\n' > "$out/signature-compatibility.txt"
fi

adb shell svc wifi disable
adb shell svc data disable
adb install "$candidate" > "$out/fresh-install.txt"
probe fresh-offline
adb uninstall "$package" >/dev/null

# Normalize only the previous test APK when configured keys differ.
if [[ -n $compatible_baseline && -f $compatible_baseline ]]; then
  adb install "$compatible_baseline" > "$out/update-baseline-install.txt"
else
  if [[ $mode == verify-persistent ]]; then
    echo 'Falta una APK anterior compatible con la firma persistente LAB.' >&2
    exit 1
  fi
  "$apksigner" sign --ks "$HOME/.android/debug.keystore" --ks-key-alias androiddebugkey \
    --ks-pass pass:android --key-pass pass:android --out "$out/previous-test.apk" "$baseline"
  adb install "$out/previous-test.apk" > "$out/update-baseline-install.txt"
  rm "$out/previous-test.apk"
fi
if [[ $mode == verify-persistent ]]; then
  probe update-baseline-offline
else
  probe update-baseline-offline || true
fi
adb shell dumpsys package "$package" | grep 'firstInstallTime=' > "$out/install-time-before.txt"
adb install -r "$candidate" > "$out/update-install.txt"
adb shell dumpsys package "$package" | grep 'firstInstallTime=' > "$out/install-time-after.txt"
cmp "$out/install-time-before.txt" "$out/install-time-after.txt"
if [[ $mode == verify-persistent ]]; then
  adb shell dumpsys package "$package" > "$out/update-package.txt"
  grep -Eq "versionCode=${candidate_version}([[:space:]]|$)" "$out/update-package.txt"
fi
probe update-offline
