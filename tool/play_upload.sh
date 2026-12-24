#!/usr/bin/env bash
# Upload the release bundle to internal testing (README, "Google Play").
#
#   tool/play_upload.sh --notes-ja "..." [--notes-en "..."] [--publish] [bundle.aab]
#   tool/play_upload.sh --publish-draft
#
# Without --publish the release is saved as a draft, which --publish-draft or
# Play Console publishes later. With --publish it goes to the internal testers
# at once. The bundle defaults to the one tool/build_android_release.sh made.
#
# No key file: the script gets a short-lived token of a service account
# through your own gcloud sign-in (impersonation). Two variables name them:
#   GEOREPORT_PLAY_SERVICE_ACCOUNT  the service account's address
#   CLOUDSDK_ACTIVE_CONFIG_NAME     the gcloud configuration to use
set -euo pipefail

package="org.georeport"
track=internal
api="https://androidpublisher.googleapis.com/androidpublisher/v3/applications/$package"
upload_api="https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/$package"

usage() { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//' >&2; exit "${1:-2}"; }

publish=false publish_draft=false upload_args=false notes_ja="" notes_en="" aab=""
while [ $# -gt 0 ]; do
  case "$1" in
    --publish) publish=true ;;
    --publish-draft) publish_draft=true ;;
    --notes-ja) [ $# -ge 2 ] || usage; notes_ja="$2"; upload_args=true; shift ;;
    --notes-en) [ $# -ge 2 ] || usage; notes_en="$2"; upload_args=true; shift ;;
    -h|--help) usage 0 ;;
    -*) echo "Unknown option: $1" >&2; usage ;;
    *) [ -z "$aab" ] || { echo "Only one bundle path." >&2; usage; }; aab="$1"; upload_args=true ;;
  esac
  shift
done
if $publish_draft && { $publish || $upload_args; }; then
  echo "--publish-draft takes nothing else: it publishes the draft already in Play." >&2
  usage
fi

# A relative bundle path is relative to where the script was started.
case "$aab" in ""|/*) ;; *) aab="$PWD/$aab" ;; esac
cd "$(dirname "$0")/.."
# shellcheck source=tool/play_common.sh
. tool/play_common.sh

service_account="${GEOREPORT_PLAY_SERVICE_ACCOUNT:-}"
[ -n "$service_account" ] || fail "Set GEOREPORT_PLAY_SERVICE_ACCOUNT (README, \"Google Play\")."
# Required, so that the token never comes from whichever account is active.
[ -n "${CLOUDSDK_ACTIVE_CONFIG_NAME:-}" ] || fail "Set CLOUDSDK_ACTIVE_CONFIG_NAME (README, \"Google Play\")."
export CLOUDSDK_ACTIVE_CONFIG_NAME
need gcloud curl jq

if ! $publish_draft; then
  need keytool
  version="$(app_version)"
  aab="${aab:-$(bundle_path "$version")}"
  # The file name carries the version, so an older bundle is not mistaken for
  # the current one.
  [ "$(basename "$aab")" = "$(basename "$(bundle_path "$version")")" ] ||
    fail "$aab is not named after version $version in pubspec.yaml."
  [ -f "$aab" ] || fail "No bundle at $aab; run tool/build_android_release.sh first."
  [ -n "$notes_ja" ] || fail "Release notes in Japanese are required (--notes-ja)."
  for notes in "$notes_ja" "$notes_en"; do
    # jq counts characters, also when the shell's locale is not UTF-8.
    [ "$(jq -rn --arg s "$notes" '$s | length')" -le 500 ] || fail "Release notes are limited to 500 characters."
  done
  check_signer "$aab"
fi

call() { # method url [curl args]; prints the answer, fails with Google's message
  # The token goes to curl through a file descriptor, not the command line (ps).
  local method="$1" url="$2" out status
  shift 2
  out="$(curl -sS -X "$method" -H @<(printf 'Authorization: Bearer %s\n' "$token") \
    -w '\n%{http_code}' "$@" "$url")" || true
  status="${out##*$'\n'}"
  out="${out%$'\n'*}"
  if [ "${status:0:1}" != 2 ]; then
    echo "$method $url: HTTP $status" >&2
    jq -r '.error.message // .' <<<"$out" >&2 2>/dev/null || echo "$out" >&2
    return 1
  fi
  printf '%s' "$out"
}

token="$(gcloud auth print-access-token)" || fail "gcloud is not signed in (README, \"Google Play\")."
token="$(call POST \
  "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/${service_account}:generateAccessToken" \
  -H "Content-Type: application/json" \
  -d '{"scope":["https://www.googleapis.com/auth/androidpublisher"],"lifetime":"1800s"}' |
  jq -r '.accessToken // empty')" || true
[ -n "$token" ] || fail "Could not get a token for the service account (your account needs Service Account Token Creator on it)."

edit="$(call POST "$api/edits" -H "Content-Type: application/json" -d '{}' | jq -r '.id // empty')"
[ -n "$edit" ] || fail "Google Play did not open an edit."
# Drop the edit if anything below fails, so no half-done change is left open.
trap 'call DELETE "$api/edits/$edit" >/dev/null 2>&1 || true' EXIT

save_release() { # release JSON; replaces what is on the track
  jq -n --arg track "$track" --argjson release "$1" '{track: $track, releases: [$release]}' |
    call PUT "$api/edits/$edit/tracks/$track" -H "Content-Type: application/json" -d @- >/dev/null
  call POST "$api/edits/$edit:commit" -H "Content-Length: 0" >/dev/null
  trap - EXIT
}

if $publish_draft; then
  drafts="$(call GET "$api/edits/$edit/tracks/$track" |
    jq -c '[.releases[]? | select(.status == "draft")]')"
  [ "$(jq length <<<"$drafts")" = 1 ] ||
    fail "There must be exactly one draft on $track testing; check Play Console."
  save_release "$(jq -c '.[0] | .status = "completed"' <<<"$drafts")"
  echo "Published the draft $(jq -r '.[0] | "\(.name // "without a name") (version code \((.versionCodes // []) | join(", ")))"' <<<"$drafts") to $track testing."
  exit 0
fi

code="${version##*+}"
echo "Uploading $aab to $package ..."
uploaded="$(call POST "$upload_api/edits/$edit/bundles?uploadType=media" \
  -H "Content-Type: application/octet-stream" --data-binary "@$aab" | jq -r .versionCode)"
[ "$uploaded" = "$code" ] || fail "Play reads version code $uploaded, pubspec.yaml says $code."

status=draft
$publish && status=completed
release="$(jq -cn --arg code "$code" --arg name "$version" --arg status "$status" \
  --arg ja "$notes_ja" --arg en "$notes_en" '{
    name: $name, versionCodes: [$code], status: $status,
    releaseNotes: ([{language: "ja-JP", text: $ja}]
      + (if $en == "" then [] else [{language: "en-US", text: $en}] end))
  }')"
save_release "$release"

if $publish; then
  echo "Published $version to $track testing."
else
  echo "Saved $version as a draft on $track testing. Publish it with tool/play_upload.sh --publish-draft or in Play Console."
fi
