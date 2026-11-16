#!/usr/bin/env bash
# Publishes one signed app bundle to Google Play, calling the Play Developer API
# directly: open an edit, upload the bundle (and its R8 mapping), set the track's
# release with its notes, commit the edit.
#
# It replaces a community action so that the Play service account is only ever
# read by code in this repository (docs/android-release.md, "The upload is our
# own script"). Nothing here is installed: bash, curl, openssl and jq are on
# every GitHub runner.
#
# Input, all through the environment (never arguments, never the script text):
#   PLAY_SERVICE_ACCOUNT_JSON  the service-account JSON, whole
#   PLAY_PACKAGE               application id
#   PLAY_BUNDLE                path to the .aab
#   PLAY_TRACK                 internal | alpha | beta | production
#   PLAY_STATUS                completed | draft
#   PLAY_NOTES_DIR             folder of whatsnew-<locale> files (optional)
#   PLAY_MAPPING               path to mapping.txt (optional)
#   PLAY_NOT_SENT_FOR_REVIEW   "true" commits without sending for review
#   PLAY_API                   API origin; only the self-test sets it
set -euo pipefail

: "${PLAY_SERVICE_ACCOUNT_JSON:?}" "${PLAY_PACKAGE:?}" "${PLAY_BUNDLE:?}" "${PLAY_TRACK:?}" "${PLAY_STATUS:?}"
api="${PLAY_API:-https://androidpublisher.googleapis.com}"
app="androidpublisher/v3/applications/$PLAY_PACKAGE"

fail() {
  echo "::error::$1"
  exit 1
}

case "$PLAY_STATUS" in
  completed | draft) ;;
  # A staged rollout needs a user fraction, which this workflow has no input for.
  *) fail "Release status '$PLAY_STATUS' is not supported here: use completed or draft, and start a staged rollout from the Play Console." ;;
esac
[ -f "$PLAY_BUNDLE" ] || fail "No bundle at $PLAY_BUNDLE."
if [ -n "${PLAY_MAPPING:-}" ] && [ ! -f "$PLAY_MAPPING" ]; then
  fail "No mapping file at $PLAY_MAPPING."
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
body="$work/body"
status=000

# call METHOD URL [curl arguments]: the answer goes to $body, its code to $status.
# 000 is "no answer at all" (refused, reset, timed out).
call() {
  local method="$1" url="$2"
  shift 2
  status="$(curl -sS -o "$body" -w '%{http_code}' -X "$method" "$url" "$@")" || status=000
}
ok() { [ "${status:0:1}" = "2" ]; }
# Play answers errors as JSON; a gateway answers with an HTML page nobody needs to read.
answer() { jq -r '.error.message? // .error_description? // (.error | strings) // empty' "$body" 2>/dev/null || true; }

# --- Sign in -------------------------------------------------------------------
# A service account signs a short-lived claim with its private key and swaps it
# for an access token. The key goes to openssl through a pipe, never to disk.
b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
client_email="$(jq -er '.client_email' <<<"$PLAY_SERVICE_ACCOUNT_JSON")"
token_uri="$(jq -r '.token_uri // "https://oauth2.googleapis.com/token"' <<<"$PLAY_SERVICE_ACCOUNT_JSON")"
now="$(date +%s)"
claim="$(jq -cn --arg iss "$client_email" --arg aud "$token_uri" --argjson iat "$now" \
  '{iss: $iss, scope: "https://www.googleapis.com/auth/androidpublisher", aud: $aud, iat: $iat, exp: ($iat + 600)}')"
unsigned="$(printf '%s' '{"alg":"RS256","typ":"JWT"}' | b64url).$(printf '%s' "$claim" | b64url)"
signature="$(printf '%s' "$unsigned" |
  openssl dgst -sha256 -sign <(jq -er '.private_key' <<<"$PLAY_SERVICE_ACCOUNT_JSON") 2>/dev/null | b64url)" ||
  fail "PLAY_SERVICE_ACCOUNT_JSON's private_key could not sign the request. Paste the whole JSON file, unencoded. Nothing was uploaded."

call POST "$token_uri" \
  --data-urlencode 'grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer' \
  --data-urlencode "assertion=$unsigned.$signature"
if ! ok; then
  # Google's answer when the claim is signed correctly but by a key it doesn't
  # hold for this account: the key was deleted, disabled or expired in Google
  # Cloud, or the secret is an older key's file. The key id isn't secret (it
  # names the key in the console's Keys tab), so it's printed to look for.
  if [ "$status" = 400 ] && [[ "$(answer)" == *"Invalid JWT Signature"* ]]; then
    fail "Google refused the service account (HTTP 400): Invalid JWT Signature. Google holds no active key $(jq -r '.private_key_id // "(no private_key_id)"' <<<"$PLAY_SERVICE_ACCOUNT_JSON") for $client_email: it was deleted, disabled or expired in Google Cloud, or PLAY_SERVICE_ACCOUNT_JSON is an older key's file. Create a new JSON key for that service account and paste it into the secret. Nothing was uploaded."
  fi
  fail "Google refused the service account (HTTP $status): $(answer). Nothing was uploaded."
fi
token="$(jq -er '.access_token' "$body")" || fail "Google's sign-in answer held no access token. Nothing was uploaded."
echo "::add-mask::$token"
auth=(-H "Authorization: Bearer $token")

# --- Edit ----------------------------------------------------------------------
# An edit is Play's draft of a change. Nothing in it exists for anyone until the
# commit, so every failure before the commit leaves Play as it was.
call POST "$api/$app/edits" "${auth[@]}" -H 'Content-Type: application/json' -d '{}'
ok || fail "Could not open an edit on Play (HTTP $status): $(answer). Nothing was uploaded."
edit="$(jq -er '.id' "$body")"
echo "Opened edit $edit for $PLAY_PACKAGE"

# --upload-file streams the file; --data-binary would read all 120 MB into memory.
echo "Uploading $PLAY_BUNDLE"
call POST "$api/upload/$app/edits/$edit/bundles?uploadType=media" "${auth[@]}" \
  -H 'Content-Type: application/octet-stream' --upload-file "$PLAY_BUNDLE" --max-time 1800
ok || fail "Play refused the bundle (HTTP $status): $(answer). The edit was not committed, so nothing shipped and the versionCode is not used."
version_code="$(jq -er '.versionCode' "$body")"
echo "Successfully uploaded 1 artifacts (versionCode $version_code)"

# The release build runs R8, so without the mapping every stack trace in the
# Play Console is obfuscated.
if [ -n "${PLAY_MAPPING:-}" ]; then
  call POST "$api/upload/$app/edits/$edit/apks/$version_code/deobfuscationFiles/proguard?uploadType=media" "${auth[@]}" \
    -H 'Content-Type: application/octet-stream' --upload-file "$PLAY_MAPPING" --max-time 600
  ok || fail "Play refused the mapping file (HTTP $status): $(answer). The edit was not committed, so nothing shipped and the versionCode is not used."
  echo "Uploaded the R8 mapping file"
fi

# One whatsnew-<locale> file per locale, written by the preflight step.
notes='[]'
if [ -n "${PLAY_NOTES_DIR:-}" ]; then
  for file in "$PLAY_NOTES_DIR"/whatsnew-*; do
    [ -f "$file" ] || continue
    notes="$(jq -c --arg language "${file##*/whatsnew-}" --rawfile text "$file" \
      '. + [{language: $language, text: ($text | sub("\\s+$"; ""))}]' <<<"$notes")"
  done
fi
release="$(jq -cn --arg track "$PLAY_TRACK" --arg status "$PLAY_STATUS" --arg code "$version_code" --argjson notes "$notes" \
  '{track: $track, releases: [{status: $status, versionCodes: [$code], releaseNotes: $notes}]}')"
call PUT "$api/$app/edits/$edit/tracks/$PLAY_TRACK" "${auth[@]}" -H 'Content-Type: application/json' -d "$release"
ok || fail "Play refused the $PLAY_TRACK release (HTTP $status): $(answer). The edit was not committed, so nothing shipped and the versionCode is not used."
echo "Set the $PLAY_TRACK track to versionCode $version_code ($PLAY_STATUS, $(jq length <<<"$notes") locale(s) of notes)"

# --- Commit --------------------------------------------------------------------
# The one call that changes anything, sent exactly once. A retry would open a
# second edit for the same versionCode and, had the first commit gone through,
# be refused with a more confusing error (docs/android-release.md, "A 502 from Play").
commit="$api/$app/edits/$edit:commit"
if [ "${PLAY_NOT_SENT_FOR_REVIEW:-false}" = "true" ]; then
  commit="$commit?changesNotSentForReview=true"
fi
echo "Committing the Edit"
call POST "$commit" "${auth[@]}" -H 'Content-Length: 0' --max-time 600
if ok; then
  echo "Committed: versionCode $version_code is on the $PLAY_TRACK track."
  exit 0
fi
case "$status" in
  408 | 429)
    # A timeout or a throttle can come from a gateway in front of Play, which
    # says nothing about whether the commit behind it finished.
    fail "The commit got no usable answer (HTTP $status). Play may or may not have taken versionCode $version_code: check the $PLAY_TRACK track in the Play Console before running again (docs/android-release.md, \"The upload step failed after Committing the Edit\")."
    ;;
  4??)
    # Play read the commit and said no, so the edit is discarded.
    fail "Play refused to commit the edit (HTTP $status): $(answer). Nothing was committed, so the versionCode is not used."
    ;;
  *)
    # A gateway error, a timeout or a dropped connection says nothing about
    # whether Play finished the commit behind it.
    fail "The commit got no usable answer (HTTP $status). Play may or may not have taken versionCode $version_code: check the $PLAY_TRACK track in the Play Console before running again (docs/android-release.md, \"The upload step failed after Committing the Edit\")."
    ;;
esac
