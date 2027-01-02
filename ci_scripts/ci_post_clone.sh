#!/bin/bash
# Xcode Cloud runs this right after it has fetched the code, before it builds.
#
# The branch `store` becomes the version for the App Store, with the number in `store-version`, for iPad
# and iPhone. Every other branch is for TestFlight.
set -euo pipefail
cd "$CI_PRIMARY_REPOSITORY_PATH"

if [ "${CI_BRANCH:-}" = store ]; then
  echo "This is the version for the App Store."
  project=SquaredNotebook.xcodeproj/project.pbxproj
  sed -i '' -E "s/MARKETING_VERSION = [^;]+;/MARKETING_VERSION = $(cat ci_scripts/store-version);/" "$project"
  # What isn't meant for everybody yet stays out (Edition.swift).
  /usr/libexec/PlistBuddy -c "Set :AppStoreEdition true" Info.plist
  # Only for the bump test, which the store version doesn't have.
  /usr/libexec/PlistBuddy -c "Delete :NSBonjourServices" -c "Delete :NSLocalNetworkUsageDescription" Info.plist
fi
# Who the app is for Google. Every copy of the app contains it, so it isn't a secret. The variable GOOGLE_CLIENT_ID in
# the workflow would win over it.
client="${GOOGLE_CLIENT_ID:-997971183591-t4fjb24e7v6qh6mg9aose68pafnbqa40.apps.googleusercontent.com}"
/usr/libexec/PlistBuddy -c "Set :GoogleClientID $client" Info.plist

# Qwen needs Metal's compiler, which Xcode 26 and later no longer bring along.
xcrun metal --version > /dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain

command -v pod > /dev/null || brew install cocoapods
# --deployment: exactly the versions in Podfile.lock, or stop.
pod install --deployment
