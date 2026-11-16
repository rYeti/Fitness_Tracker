#!/usr/bin/env bash
# Installs stable Flutter $2 from Flutter's own release archive into $1 and
# puts it on the job's PATH. It stands in for a community setup
# action in the release job, which holds the upload keystore and the Play
# service account (docs/android-release.md, "The upload is our own script").
# The archive is checked against the SHA-256 the release list names for it.
set -euo pipefail
dest="${1:?where to install}"
want="${2:?which stable version}"
releases=https://storage.googleapis.com/flutter_infra_release/releases
fetch() { curl -fsSL --retry 8 --retry-all-errors --retry-delay 15 "$@"; }

read -r version archive sha256 < <(fetch "$releases/releases_linux.json" | jq -er --arg want "$want" '
  first(.releases[] | select(.version == $want and .channel == "stable"))
  | "\(.version) \(.archive) \(.sha256)"') || true
[ -n "${sha256:-}" ] || { echo "::error::Flutter's release list has no stable $want."; exit 1; }

mkdir -p "$dest"
fetch -o "$dest/flutter.tar.xz" "$releases/$archive"
echo "$sha256  $dest/flutter.tar.xz" | sha256sum -c -
tar -xJf "$dest/flutter.tar.xz" -C "$dest"
rm "$dest/flutter.tar.xz"

# The archive is a git checkout made by another user, which git refuses to read.
git config --global --add safe.directory "$dest/flutter"
if [ -n "${GITHUB_PATH:-}" ]; then
  echo "$dest/flutter/bin" >> "$GITHUB_PATH"
fi
"$dest/flutter/bin/flutter" --version
echo "Installed Flutter $version"
