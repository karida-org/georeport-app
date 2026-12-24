# shellcheck shell=bash
# Shared by the Google Play scripts; not meant to be run on its own.

# SHA-256 of the upload key's certificate. It is public: every APK on the
# releases page since v0.1.1 carries it.
upload_sha256="31:A0:C0:23:6E:65:2D:8D:D9:C1:5B:3F:25:C6:82:79:0F:E1:DE:1D:CE:E5:AB:BD:C6:E9:07:4F:F9:D3:D8:C0"

fail() { echo "$1" >&2; exit 1; }

need() {
  local tool
  for tool in "$@"; do
    command -v "$tool" >/dev/null || fail "$tool is needed on PATH."
  done
}

# The version in pubspec.yaml, for example 1.2.3+4 (4 is the version code).
app_version() {
  local version
  version="$(awk '/^version:/ {print $2; exit}' pubspec.yaml)"
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+\+[1-9][0-9]*$ ]] ||
    fail "pubspec.yaml needs a version like 1.2.3+4, not \"$version\"."
  echo "$version"
}

bundle_path() { echo "dist/georeport-$1.aab"; }

# Stops unless the bundle $1 is signed with the upload key.
check_signer() {
  local signer
  signer="$(keytool -printcert -jarfile "$1" 2>/dev/null |
    awk '/SHA256:/ {print $2; exit}' || true)"
  [ "$signer" = "$upload_sha256" ] ||
    fail "$1 is not signed with the upload key (signer SHA-256: ${signer:-none}). Do not upload it."
}
