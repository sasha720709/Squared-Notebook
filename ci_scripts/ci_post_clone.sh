#!/bin/bash
# Xcode Cloud runs this right after it has fetched the code, before it builds.
#
# The branch `store` becomes the version for the App Store: 1.0, for the iPad, without Google
# Drive and without the signs of Claude, Gemini and Qwen. Every other branch is for TestFlight.
# The same rules are in .github/workflows/testflight.yml, as long as GitHub builds too.
set -euo pipefail
cd "$CI_PRIMARY_REPOSITORY_PATH"

if [ "${CI_BRANCH:-}" = store ]; then
  echo "This is the version for the App Store."
  project=SquaredNotebook.xcodeproj/project.pbxproj
  sed -i '' -E 's/MARKETING_VERSION = [^;]+;/MARKETING_VERSION = 1.0;/; s/TARGETED_DEVICE_FAMILY = [^;]+;/TARGETED_DEVICE_FAMILY = 2;/' "$project"
  rm -r SquaredNotebook/Assets.xcassets/{Mark,Gemini,Qwen}.imageset
  client=""
else
  client="${GOOGLE_CLIENT_ID:-}"
  [ -n "$client" ] || echo "warning: This build has no Google Drive: the variable GOOGLE_CLIENT_ID is missing in the workflow."
fi
# A variable of the workflow reaches this script, but not Xcode's build settings, so it is written down here.
/usr/libexec/PlistBuddy -c "Set :GoogleClientID $client" Info.plist

# Qwen needs Metal's compiler, which Xcode 26 and later no longer bring along.
xcrun metal --version > /dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain

command -v pod > /dev/null || brew install cocoapods
# --deployment: exactly the versions in Podfile.lock, or stop.
pod install --deployment
