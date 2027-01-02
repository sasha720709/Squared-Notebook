#!/bin/bash
# Xcode Cloud runs this after building. If it fails, the build is not sent to TestFlight.
# It looks at the finished app: without iCloud in its signature, the app would silently save nothing there.
set -euo pipefail
[ "${CI_XCODEBUILD_ACTION:-}" = archive ] && [ "${CI_XCODEBUILD_EXIT_CODE:-0}" = 0 ] || exit 0

look() { # app
  rights=$(codesign -d --entitlements - --xml "$1" 2>/dev/null)
  case "$rights" in
    *iCloud.com.sasha.squarednotebook*) ;;
    *) echo "error: iCloud is missing in the signature of $1"; exit 1 ;;
  esac
  case "$rights" in
    *com.apple.developer.applesignin*) ;;
    *) echo "error: Sign in with Apple is missing in the signature of $1"; exit 1 ;;
  esac
  # The share menu puts files into a folder that both have to be able to reach.
  for one in "$1" "$1/PlugIns/ShareMenu.appex"; do
    codesign -d --entitlements - --xml "$one" 2>/dev/null | grep -q group.com.sasha.squarednotebook ||
      { echo "error: The shared folder is missing in the signature of $one"; exit 1; }
  done
  say() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Info.plist"; }
  app=$1
  [ "$(say AppStoreEdition)" = "$([ "${CI_BRANCH:-}" = store ] && echo true || echo false)" ] ||
    { echo "error: The app believes that it is the other edition."; exit 1; }
  if [ "${CI_BRANCH:-}" = store ]; then
    [ "$(say CFBundleShortVersionString)" = "$(cat "$CI_PRIMARY_REPOSITORY_PATH/ci_scripts/store-version")" ] && [ "$(say UIDeviceFamily | tr -dc 0-9)" = 12 ] ||
      { echo "error: This isn't the version for the App Store."; exit 1; }
  fi
  echo "Looks right: $(say CFBundleShortVersionString) ($(say CFBundleVersion)), with iCloud."
}

look "$CI_ARCHIVE_PATH/Products/Applications/SquaredNotebook.app"

# The one that goes to Apple, signed anew.
if [ -n "${CI_APP_STORE_SIGNED_APP_PATH:-}" ]; then
  ipa=$(find "$CI_APP_STORE_SIGNED_APP_PATH" -name '*.ipa' | head -1)
  if [ -n "$ipa" ]; then
    out=$(mktemp -d)
    unzip -q "$ipa" -d "$out"
    look "$out/Payload/SquaredNotebook.app"
  fi
fi
