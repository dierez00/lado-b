#!/usr/bin/env bash
# Builds the signed release APK for the production API.
#
#   scripts/android-release.sh https://<your-railway-domain>
#   API_BASE_URL=https://<your-railway-domain> scripts/android-release.sh
#
# Requires frontend/android/key.properties (copy key.properties.example) that
# points at the owner-held keystore. The build fails if it is missing. The
# result is frontend/build/app/outputs/flutter-apk/app-release.apk (all ABIs);
# pass --arm64 for a smaller arm64-only APK (app-arm64-v8a-release.apk).
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }

arm64=0
url=${API_BASE_URL:-}
for arg in "$@"; do
  case "$arg" in
    --arm64) arm64=1 ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "Unknown option: $arg" ;;
    *) url=$arg ;;
  esac
done

[ -n "$url" ] || die "Pass the HTTPS API origin, for example: $0 https://lado-b-api.up.railway.app"
case "$url" in
  https://*) ;;
  *) die "API_BASE_URL must be an https:// origin (got '$url')." ;;
esac
case "${url#https://}" in
  */*|*\?*|*\#*|*@*) die "API_BASE_URL must be an origin only: scheme and host, no path, query or credentials." ;;
esac
command -v flutter >/dev/null 2>&1 || die "flutter was not found on PATH (version in frontend/.fvmrc)."
[ -f frontend/android/key.properties ] || die "frontend/android/key.properties is missing. Copy key.properties.example and point it at your keystore (keytool command inside)."

args=(build apk --release "--dart-define=API_BASE_URL=$url")
[ "$arm64" = 1 ] && args+=(--target-platform android-arm64 --split-per-abi)
cd frontend
flutter "${args[@]}"
