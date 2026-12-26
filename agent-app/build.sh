#!/bin/sh
# Builds the app on a Mac (GitHub's macOS runner). Usage: build.sh device|simulator <outdir>
set -eu
cd "$(dirname "$0")"
KIND="$1"; OUT="$2"
if [ "$KIND" = device ]; then
  SDK=iphoneos; TARGET=arm64-apple-ios17.0; PLATFORM=iPhoneOS
else
  SDK=iphonesimulator; TARGET="$(uname -m)-apple-ios17.0-simulator"; PLATFORM=iPhoneSimulator
fi
APP="$OUT/FormulaAgent.app"
rm -rf "$APP"; mkdir -p "$APP"
xcrun -sdk "$SDK" swiftc -O -parse-as-library -swift-version 5 -target "$TARGET" \
  -sdk "$(xcrun --sdk "$SDK" --show-sdk-path)" Sources/*.swift -o "$APP/FormulaAgent"
cp Info.plist "$APP/Info.plist"
xcrun actool Assets.xcassets --compile "$APP" --platform "$SDK" --minimum-deployment-target 17.0 \
  --app-icon AppIcon --output-partial-info-plist "$OUT/icons.plist" >/dev/null
/usr/libexec/PlistBuddy -c "Merge $OUT/icons.plist" "$APP/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms array" \
  -c "Add :CFBundleSupportedPlatforms:0 string $PLATFORM" \
  -c "Add :DTPlatformName string $SDK" "$APP/Info.plist"
if [ -n "${BUILD_NUMBER:-}" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP/Info.plist"
fi
