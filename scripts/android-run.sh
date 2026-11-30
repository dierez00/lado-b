#!/usr/bin/env bash
# Runs the debug app on a USB Android phone against the local API.
# Start the backend first with scripts/dev-up.sh.
#
#   scripts/android-run.sh                  flutter run on the only connected phone
#   scripts/android-run.sh --device SERIAL  pick a phone when several are connected
#   scripts/android-run.sh --apk            low-storage option: build an arm64-only
#                                           debug APK and install it with adb -r
#                                           instead of flutter run (no hot reload)
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

serial=${ANDROID_SERIAL:-}
apk=0
while [ $# -gt 0 ]; do
  case "$1" in
    --device) serial=${2:?--device needs a serial from adb devices}; shift ;;
    --apk) apk=1 ;;
    -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
say() { printf '==> %s\n' "$*"; }

adb_bin=$(command -v adb || true)
for sdk in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}"; do
  [ -n "$adb_bin" ] || { [ -n "$sdk" ] && [ -x "$sdk/platform-tools/adb" ] && adb_bin=$sdk/platform-tools/adb; }
done
[ -n "$adb_bin" ] || die "adb was not found. Install Android platform-tools or set ANDROID_HOME."
flutter_bin=$(command -v flutter || true)
[ -n "$flutter_bin" ] || die "flutter was not found on PATH (version in frontend/.fvmrc)."

adb() { "$adb_bin" "$@"; }

devices=$(adb devices | tail -n +2 | awk 'NF')
ready=$(printf '%s\n' "$devices" | awk '$2=="device"{print $1}')
if [ -z "$serial" ]; then
  count=$(printf '%s' "$ready" | grep -c . || true)
  if [ "$count" -eq 0 ]; then
    printf '%s\n' "$devices" | awk '$2=="unauthorized"{print "Unlock the phone and accept the USB debugging prompt for " $1}' >&2
    die "No authorized Android device found. Connect a phone with USB debugging enabled; 'adb devices' must list it as 'device'."
  elif [ "$count" -gt 1 ]; then
    die "Several devices are connected ($(printf '%s' "$ready" | tr '\n' ' ')). Pass --device SERIAL."
  fi
  serial=$ready
else
  printf '%s\n' "$ready" | grep -qx "$serial" || die "Device $serial is not listed as 'device' by adb."
fi

say "Forwarding the phone's 127.0.0.1:3333 to this computer"
adb -s "$serial" reverse tcp:3333 tcp:3333

if ! curl --silent --fail --max-time 3 http://127.0.0.1:3333/health >/dev/null 2>&1; then
  echo "warning: the API is not answering on http://127.0.0.1:3333. Run scripts/dev-up.sh first." >&2
fi

abi=$(adb -s "$serial" shell getprop ro.product.cpu.abi | tr -d '\r')
case "$abi" in
  arm64-v8a) platform=android-arm64 ;;
  armeabi-v7a) platform=android-arm ;;
  x86_64) platform=android-x64 ;;
  *) die "Unsupported device ABI: $abi" ;;
esac
define=--dart-define=API_BASE_URL=http://127.0.0.1:3333

cd frontend
flutter pub get
if [ "$apk" = 1 ]; then
  [ "$platform" = android-arm64 ] || die "--apk only supports arm64 phones; use flutter run instead."
  say "Building an arm64-only debug APK"
  flutter build apk --debug --target-platform android-arm64 --split-per-abi "$define"
  say "Installing on $serial"
  adb -s "$serial" install -r build/app/outputs/flutter-apk/app-arm64-v8a-debug.apk
  echo "Installed. Open LADO B on the phone; keep this computer connected for adb reverse."
else
  say "Running on $serial ($platform)"
  flutter run -d "$serial" --target-platform "$platform" "$define"
fi
