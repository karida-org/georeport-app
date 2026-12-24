#!/usr/bin/env bash
# Build the signed Android App Bundle for Google Play (README, "Google Play").
#
#   tool/build_android_release.sh [--check]
#
# --check runs the checks and stops before anything is built or signed.
#
# android/key.properties (git-ignored) names the keystore and the key. The
# password stays in the password manager: GEOREPORT_UPLOAD_PASSWORD_REF holds
# only its secret reference (op://<vault>/<item>/<field>), which `op run`
# resolves for the build alone, so it is never written to disk or printed.
# The script fails unless the bundle is signed with the upload key.
set -euo pipefail

usage() { sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//' >&2; exit "${1:-2}"; }

check_only=false
case "$#:${1:-}" in
  0:) ;;
  1:--check) check_only=true ;;
  1:-h|1:--help) usage 0 ;;
  *) usage ;;
esac
cd "$(dirname "$0")/.."
# shellcheck source=tool/play_common.sh
. tool/play_common.sh

# Only a reference is accepted, never the password itself; the value is not
# printed in either case.
case "${GEOREPORT_UPLOAD_PASSWORD_REF:-}" in
  op://?*/?*/?*) ;;
  *) fail "Set GEOREPORT_UPLOAD_PASSWORD_REF to the secret reference of the upload key's password (op://<vault>/<item>/<field>), not to the password." ;;
esac
[ -f android/key.properties ] || fail "Missing android/key.properties (README, \"Google Play\")."
if grep -Eq '^[[:space:]]*(storePassword|keyPassword)' android/key.properties; then
  fail "Take the passwords out of android/key.properties; this script reads them from the password manager."
fi
need op flutter keytool
version="$(app_version)"
bundle="$(bundle_path "$version")"

if $check_only; then
  echo "Checks passed (version $version). Nothing was built."
  exit 0
fi

mkdir -p dist
rm -f "$bundle" # never leave an older bundle under this name if the build fails

# android/app/build.gradle.kts reads this variable. The reference is dropped
# from the environment, so the build gets the password only once.
export GEOREPORT_UPLOAD_STORE_PASSWORD="$GEOREPORT_UPLOAD_PASSWORD_REF"
unset GEOREPORT_UPLOAD_PASSWORD_REF
# No Gradle daemon, or it would keep the password in memory for hours.
export GRADLE_OPTS="${GRADLE_OPTS:-} -Dorg.gradle.daemon=false"
op run -- flutter build appbundle --release

built=build/app/outputs/bundle/release/app-release.aab
check_signer "$built"
cp "$built" "$bundle"
echo
echo "Bundle: $bundle, signed with the upload key."
if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
  echo "Note: it contains changes that are not committed." >&2
fi
