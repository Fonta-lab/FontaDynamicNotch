#!/bin/zsh
# Prepares a release of Fonta's Dynamic Notch for Sparkle. See RELEASING.md.
#
#   scripts/release.sh
#
# Reads the version from project.yml, builds and checks the app, makes the zip,
# and updates appcast.xml. It publishes NOTHING: the GitHub release and the push
# of appcast.xml are done by hand afterwards (RELEASING.md, steps 4-6).
set -euo pipefail
cd "${0:A:h}/.."

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
REPO="Fonta-lab/FontaDynamicNotch"
TEAM="FSB3QG2BP4"
SPARKLE_BIN="build/SourcePackages/artifacts/sparkle/Sparkle/bin"

VERSION=$(sed -n 's/^ *MARKETING_VERSION: "\(.*\)"/\1/p' project.yml)
BUILD=$(sed -n 's/^ *CURRENT_PROJECT_VERSION: "\(.*\)"/\1/p' project.yml)
NOTES="release-notes/$VERSION.md"
WORK="build/sparkle-release"
ZIP_NAME="FontaDynamicNotch-$VERSION.zip"

say() { print -P "%B==> $1%b"; }
fail() { print -P "%F{red}✗ $1%f"; exit 1; }

say "Releasing $VERSION (build $BUILD)"
[[ -f "$NOTES" ]] || fail "Write the release notes first: $NOTES"

# The build number must be higher than every version already in the feed,
# or Sparkle will not see the update.
if [[ -f appcast.xml ]]; then
  for v in $(sed -n 's/.*<sparkle:version>\([0-9]*\)<\/sparkle:version>.*/\1/p' appcast.xml); do
    (( BUILD > v )) || fail "Build $BUILD is not higher than build $v already in appcast.xml. Raise CURRENT_PROJECT_VERSION."
  done
fi

say "1/4 Building"
.tools/xcodegen/bin/xcodegen generate -q
xcodebuild -project FontaDynamicNotch.xcodeproj -scheme FontaDynamicNotch \
  -configuration Release -derivedDataPath build clean build -quiet 2>&1 \
  | grep -E "error:|warning:" | grep -v -E "CoreSimulator|appintentsmetadata|DVTPlugIn" || true
APP="build/Build/Products/Release/FontaDynamicNotch.app"
[[ -d "$APP" ]] || fail "Build failed"

say "2/4 Checking the code signature"
codesign --verify --deep --strict "$APP" || fail "Signature is not valid"
sig_info=$(codesign -dvv "$APP" 2>&1)
[[ "$sig_info" == *"TeamIdentifier=$TEAM"* ]] || fail "Not signed with team $TEAM"
plist_version=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$APP/Contents/Info.plist")
[[ "$plist_version" == "$BUILD" ]] || fail "App says build $plist_version, expected $BUILD"
# Notarization: skipped. This app uses the free Personal Team certificate, which
# cannot be notarized. With a paid Developer ID it would go here (RELEASING.md).

say "3/4 Making the zip"
rm -rf "$WORK"; mkdir -p "$WORK"
[[ -f appcast.xml ]] && cp appcast.xml "$WORK/"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$WORK/$ZIP_NAME"
cp "$NOTES" "$WORK/FontaDynamicNotch-$VERSION.md"

say "4/4 Signing the update and writing appcast.xml"
# Signs with the private key in the login Keychain (macOS may ask to allow access).
"$SPARKLE_BIN/generate_appcast" "$WORK" \
  --download-url-prefix "https://github.com/$REPO/releases/download/v$VERSION/" \
  --link "https://github.com/$REPO" \
  --embed-release-notes \
  --maximum-deltas 0
cp "$WORK/appcast.xml" appcast.xml
cp "$WORK/$ZIP_NAME" "$ZIP_NAME"

say "Done. Nothing has been published."
print "  Zip:     $ZIP_NAME"
print "  Appcast: appcast.xml (updated, not committed)"
print "Next: follow RELEASING.md steps 4-6."
