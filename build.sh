#!/bin/bash
# Builds "Glance Translate.app" into ./build.noindex (".noindex" keeps Spotlight/Launchpad from listing a second copy)
#   ./build.sh           build and run from the project folder
#   ./build.sh build     build only, don't run
#   ./build.sh install   build and copy to /Applications (needed for the right-click Services menu)
#   ./build.sh dmg       build for Apple silicon + Intel and make dist/GlanceTranslate-<version>.dmg
#   ./build.sh appstore  Mac App Store edition: sandboxed, no updater, no Accessibility, keys in the Keychain.
#                        Set APPSTORE_SIGN_ID, INSTALLER_ID, TEAM_ID and PROFILE to sign it for upload
#                        (see APPSTORE.md). Without them it is signed locally so you can test the sandbox.
set -euo pipefail
cd "$(dirname "$0")"

MODE="${1:-run}"
if [[ "$MODE" == "appstore" ]]; then
    SCHEME="Glance Translate (App Store)"; OUT="build.noindex/appstore"
else
    SCHEME="Glance Translate"; OUT="build.noindex"
fi
DD="$OUT/derived"
APP="$OUT/Glance Translate.app"

ARGS=(-project GlanceTranslate.xcodeproj -scheme "$SCHEME" -configuration Release -derivedDataPath "$DD"
      CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" -skipMacroValidation -skipPackagePluginValidation)
if [[ "$MODE" == "dmg" || "$MODE" == "appstore" ]]; then
    # Universal binary so the download runs on every Mac.
    ARGS+=(ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO)
fi
if [[ "$MODE" == "appstore" ]]; then
    # Own bundle id, so the App Store app and the direct app never share settings.
    BUNDLE_ID="${BUNDLE_ID:-tisobyn.GlanceTranslate}"
    ARGS+=(PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID")
fi
PB=/usr/libexec/PlistBuddy

# Strings come from Sources/GlanceTranslate/Resources/*.xcstrings; Xcode compiles them into the .lproj folders.
mkdir -p "$OUT"
LOG="$OUT/build.log"
if ! xcodebuild "${ARGS[@]}" build > "$LOG" 2>&1; then
    grep -E "error:" "$LOG" || tail -n 30 "$LOG"
    echo "Build failed. Full log: $LOG"
    exit 1
fi
BUILT="$DD/Build/Products/Release/Glance Translate.app"
rm -rf "$APP"
cp -R "$BUILT" "$APP"
# Remove debug symbols: the binary is less than half the size. The .dSYM in derived data keeps them for crash reports.
strip -rSTx "$APP/Contents/MacOS/GlanceTranslate"

if [[ "$MODE" == "appstore" && -n "${APPSTORE_SIGN_ID:-}" ]]; then
    TEAM_ID="${TEAM_ID:-T9ZCYF5F85}"
    # Real upload build: distribution certificate, provisioning profile, team id in the entitlements.
    [[ -n "${PROFILE:-}" ]] && cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
    ENT="$OUT/AppStore.entitlements"
    cp AppStore.entitlements "$ENT"
    "$PB" -c "Add :com.apple.application-identifier string $TEAM_ID.$BUNDLE_ID" "$ENT"
    "$PB" -c "Add :com.apple.developer.team-identifier string $TEAM_ID" "$ENT"
    codesign --force --options runtime --entitlements "$ENT" --sign "$APPSTORE_SIGN_ID" "$APP"
    echo "Built $APP"
    if [[ -n "${INSTALLER_ID:-}" ]]; then
        VERSION=$("$PB" -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
        mkdir -p dist
        productbuild --component "$APP" /Applications --sign "$INSTALLER_ID" "dist/GlanceTranslate-$VERSION-appstore.pkg"
        echo "Made dist/GlanceTranslate-$VERSION-appstore.pkg  (upload it with Transporter)"
    fi
    exit 0
fi

# Signing: SIGN_ID if set, else the "Glance Translate" certificate if it's in the keychain, else ad-hoc.
# A stable certificate keeps the Accessibility permission across updates; ad-hoc loses it on every build.
if [[ -z "${SIGN_ID:-}" ]]; then
    if security find-identity -p codesigning | grep -q '"Glance Translate"'; then
        SIGN_ID="Glance Translate"
    else
        SIGN_ID="-"
        echo "Note: no \"Glance Translate\" signing certificate; signing ad-hoc (Accessibility resets on each build)."
    fi
fi
if [[ "$MODE" == "appstore" ]]; then
    # Local test copy: same sandbox, but not signed for upload.
    codesign --force --entitlements AppStore.entitlements --sign "$SIGN_ID" "$APP"
else
    codesign --force --sign "$SIGN_ID" "$APP"
fi
echo "Built $APP"

if [[ "${1:-}" == "install" ]]; then
    pkill -x GlanceTranslate || true
    rm -rf "/Applications/Glance Translate.app"
    cp -R "$APP" /Applications/
    /System/Library/CoreServices/pbs -update   # refresh the Services menu
    open "/Applications/Glance Translate.app"
    echo "Installed to /Applications"
elif [[ "${1:-}" == "dmg" ]]; then
    VERSION=$("$PB" -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
    DMG="dist/GlanceTranslate-$VERSION.dmg"
    STAGE="build.noindex/dmg"
    rm -rf "$STAGE" "$DMG"
    mkdir -p "$STAGE" dist
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Applications"   # drag the app onto this to install
    hdiutil create -quiet -volname "Glance Translate" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
    codesign --force --sign "$SIGN_ID" "$DMG"
    rm -rf "$STAGE"
    echo "Made $DMG"
elif [[ "${1:-}" == "build" || "${1:-}" == "appstore" ]]; then
    echo "Run:  open \"$APP\""
else
    pkill -x GlanceTranslate || true
    while pgrep -x GlanceTranslate >/dev/null; do sleep 0.1; done   # wait for the old copy to quit
    open "$APP"
    echo "Running $APP"
fi
