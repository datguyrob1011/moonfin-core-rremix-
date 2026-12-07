#!/usr/bin/env bash
# Builds the personal Google TV (Android TV) APK that installs beside the store
# copy of Moonfin and updates itself from a feed on a home server.
#
#   UPDATE_FEED_URL=http://<server>/moonfin/version.json \
#   KEYSTORE_DIR=/path/to/keys \
#   tool/google_tv/build.sh [output-dir]
#
# KEYSTORE_DIR holds release.keystore and keystore.properties (storePassword,
# keyPassword, keyAlias). Keep them outside the repo and back them up: Android
# only installs an update signed with the same key, so a lost key means
# uninstalling and starting over.
#
# Writes moonfin-remix.apk and version.json to the output directory (default
# build/google-tv). Copy both to the folder the feed URL points at.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT_DIR="${1:-$REPO_ROOT/build/google-tv}"
FLUTTER="${FLUTTER_BIN:-flutter}"

: "${UPDATE_FEED_URL:?Set UPDATE_FEED_URL to the address of version.json}"
: "${KEYSTORE_DIR:?Set KEYSTORE_DIR to the folder with release.keystore and keystore.properties}"

for f in release.keystore keystore.properties; do
  [ -f "$KEYSTORE_DIR/$f" ] || { echo "Missing $KEYSTORE_DIR/$f" >&2; exit 1; }
done
cp "$KEYSTORE_DIR/release.keystore" "$REPO_ROOT/android/app/release.keystore"
cp "$KEYSTORE_DIR/keystore.properties" "$REPO_ROOT/android/keystore.properties"
trap 'rm -f "$REPO_ROOT/android/app/release.keystore" "$REPO_ROOT/android/keystore.properties"' EXIT

VERSION_NAME="$(grep '^version:' "$REPO_ROOT/pubspec.yaml" | sed 's/version:[[:space:]]*//; s/+.*//' | tr -d '[:space:]')"
COMMITS="$(git -C "$REPO_ROOT" rev-list --count HEAD)"
# Grows with every commit on this branch, so each build is newer than the last.
BUILD_NUMBER="$((40000000 + COMMITS))"
VERSION="$VERSION_NAME-rr.$COMMITS"

cd "$REPO_ROOT"
MOONFIN_TEST_ID_SUFFIX=".rremix" \
MOONFIN_APP_NAME="${MOONFIN_APP_NAME:-Moonfin Remix}" \
"$FLUTTER" build apk --release \
  --flavor mobile \
  --build-name "$VERSION" \
  --build-number "$BUILD_NUMBER" \
  --dart-define=DISTRIBUTION_CHANNEL=apk \
  --dart-define=UPDATE_FEED_URL="$UPDATE_FEED_URL"

mkdir -p "$OUT_DIR"
cp build/app/outputs/flutter-apk/app-mobile-release.apk "$OUT_DIR/moonfin-remix.apk"
cat > "$OUT_DIR/version.json" <<JSON
{"version": "$VERSION", "build": $BUILD_NUMBER, "apk": "moonfin-remix.apk"}
JSON
echo "Built $VERSION (build $BUILD_NUMBER) into $OUT_DIR"
