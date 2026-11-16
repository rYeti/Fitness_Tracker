#!/usr/bin/env bash
# Runs play-publish.sh end to end against fake-play.py, with a throwaway key.
# It can't prove Play accepts a release; it proves the script signs a claim a
# verifier accepts, makes the calls in order with the right bodies, and tells
# "refused" from "no answer" at the commit. Run by api.yml on every push.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"
server=""
trap '[ -n "$server" ] && kill "$server" 2>/dev/null; rm -rf "$tmp"' EXIT
failures=0

openssl genrsa -out "$tmp/key.pem" 2048 2>/dev/null
openssl rsa -in "$tmp/key.pem" -pubout -out "$tmp/pub.pem" 2>/dev/null
openssl genrsa -out "$tmp/other.pem" 2048 2>/dev/null
head -c 4096 /dev/urandom > "$tmp/app.aab"
echo "mapping" > "$tmp/mapping.txt"
mkdir "$tmp/whatsnew"
printf 'Fixes for trainers.\n\n' > "$tmp/whatsnew/whatsnew-en-US"
printf 'Korrekturen für Trainer.\n' > "$tmp/whatsnew/whatsnew-de-DE"

# run NAME FAULT [VAR=value ...]: one publish against a fresh fake. Leaves the
# script's output in $out, its exit code in $code and the fake's log in $log.
run() {
  local name="$1" fault="$2"
  shift 2
  log="$tmp/$name.log"
  : > "$log"
  rm -f "$tmp/port"
  python3 "$here/fake-play.py" "$tmp/pub.pem" "$log" "$tmp/port" "$fault" &
  server=$!
  for _ in $(seq 50); do [ -s "$tmp/port" ] && break; sleep 0.1; done
  local origin="http://127.0.0.1:$(cat "$tmp/port")"
  out="$(env \
    PLAY_SERVICE_ACCOUNT_JSON="$(jq -n --rawfile key "$tmp/${KEY:-key}.pem" --arg uri "$origin/token" \
      '{client_email: "ci@example.iam.gserviceaccount.com", private_key_id: "k-123", private_key: $key, token_uri: $uri}')" \
    PLAY_API="$origin" PLAY_PACKAGE=com.forgeform.app PLAY_BUNDLE="$tmp/app.aab" \
    PLAY_TRACK=internal PLAY_STATUS=completed PLAY_NOTES_DIR="$tmp/whatsnew" PLAY_MAPPING="$tmp/mapping.txt" \
    no_proxy=127.0.0.1 NO_PROXY=127.0.0.1 "$@" bash "$here/play-publish.sh" 2>&1)"
  code=$?
  kill "$server" 2>/dev/null
  wait "$server" 2>/dev/null
  server=""
}

check() { # check DESCRIPTION COMMAND...
  local what="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    echo "  ok    $what"
  else
    echo "  FAIL  $what"
    failures=$((failures + 1))
  fi
}
says() { grep -qF -- "$1" <<<"$out"; }
silent_on() { ! grep -qF -- "$1" <<<"$out"; }
calls() { jq -s --arg path "$1" '[.[] | select(.path | endswith($path))] | length' "$log"; }
logged() { jq -se "$1" "$log"; }

echo "A release goes through: sign in, edit, bundle, mapping, track, commit"
run happy ""
check "exits 0" [ "$code" -eq 0 ]
check "calls in order" logged '[.[].path | sub(".*/"; "")] == ["token", "edits", "bundles", "proguard", "internal", "edit-1:commit"]'
check "the bundle is sent whole, as a media upload" logged '.[2] | .bytes == 4096 and .query == "uploadType=media" and .contentType == "application/octet-stream"'
check "the track release names the uploaded versionCode and status" logged '.[4].json == {track: "internal", releases: [{status: "completed", versionCodes: ["57"], releaseNotes: .[4].json.releases[0].releaseNotes}]}'
check "notes are one entry per locale, trailing blank lines trimmed" logged '.[4].json.releases[0].releaseNotes | sort_by(.language) == [{language: "de-DE", text: "Korrekturen für Trainer."}, {language: "en-US", text: "Fixes for trainers."}]'
check "the commit is sent for review by default" logged '.[5].query == ""'
check "the log carries the markers the docs key on" says "Successfully uploaded 1 artifacts"
check "…and Committing the Edit" says "Committing the Edit"
check "the access token is masked" says "::add-mask::fake-access-token"

echo "Not sent for review"
run unsent "" PLAY_NOT_SENT_FOR_REVIEW=true
check "exits 0" [ "$code" -eq 0 ]
check "the commit carries changesNotSentForReview=true" logged '.[-1] | .path == "/androidpublisher/v3/applications/com.forgeform.app/edits/edit-1:commit" and .query == "changesNotSentForReview=true"'

echo "A draft on another track, no mapping, no notes"
run draft "" PLAY_TRACK=beta PLAY_STATUS=draft PLAY_MAPPING= PLAY_NOTES_DIR=
check "exits 0" [ "$code" -eq 0 ]
check "no mapping call" [ "$(calls proguard)" -eq 0 ]
check "the release is a draft on beta with no notes" logged '.[3] | .path == "/androidpublisher/v3/applications/com.forgeform.app/edits/edit-1/tracks/beta" and .json.releases[0].status == "draft" and .json.releases[0].releaseNotes == []'

echo "The commit is answered with a 502"
run commit502 commit-502
check "fails" [ "$code" -ne 0 ]
check "after Committing the Edit" says "Committing the Edit"
check "says it may have shipped" says "may or may not have taken versionCode 57"
check "the commit was sent exactly once" [ "$(calls :commit)" -eq 1 ]

echo "The commit's connection is dropped"
run commitdrop commit-drop
check "fails" [ "$code" -ne 0 ]
check "says it may have shipped" says "may or may not have taken versionCode 57"
check "the commit was sent exactly once" [ "$(calls :commit)" -eq 1 ]

echo "A gateway times the commit out (408)"
run commit408 commit-408
check "fails" [ "$code" -ne 0 ]
check "says it may have shipped" says "may or may not have taken versionCode 57"
check "does not say nothing was committed" silent_on "Nothing was committed"
check "the commit was sent exactly once" [ "$(calls :commit)" -eq 1 ]

echo "Play refuses the commit"
run commit400 commit-400
check "fails" [ "$code" -ne 0 ]
check "prints Play's reason" says "Changes cannot be sent for review automatically"
check "says nothing was committed" says "Nothing was committed"
check "does not say it may have shipped" silent_on "may or may not"

echo "Play refuses the bundle"
run bundle403 bundle-403
check "fails" [ "$code" -ne 0 ]
check "prints Play's reason" says "The caller does not have permission"
check "never reaches the commit" [ "$(calls :commit)" -eq 0 ]
check "never prints the commit marker" silent_on "Committing the Edit"

echo "A key Google doesn't know"
KEY=other run wrongkey ""
check "fails" [ "$code" -ne 0 ]
check "says the service account was refused" says "refused the service account"
check "names the key Google doesn't hold" says "no active key k-123 for ci@example.iam.gserviceaccount.com"
check "opens no edit" [ "$(calls /edits)" -eq 0 ]

echo "A private key that isn't one"
run badkey "" PLAY_SERVICE_ACCOUNT_JSON='{"client_email":"a@b","private_key":"not a key"}'
check "fails" [ "$code" -ne 0 ]
check "says the key could not sign" says "could not sign"
check "calls nothing" [ ! -s "$log" ]
check "prints no part of the key" silent_on "not a key"

echo "A staged rollout"
run staged "" PLAY_STATUS=inProgress
check "fails" [ "$code" -ne 0 ]
check "calls nothing" [ ! -s "$log" ]

echo
if [ "$failures" -ne 0 ]; then
  echo "$failures check(s) failed. Output of the last run:"
  echo "$out"
  exit 1
fi
echo "All checks passed."
