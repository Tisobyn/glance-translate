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

EXTRA=()
APP="build.noindex/Glance Translate.app"
if [[ "${1:-}" == "appstore" ]]; then
    EXTRA=(-Xswiftc -DAPPSTORE --scratch-path .build-appstore)
    APP="build.noindex/appstore/Glance Translate.app"
fi

if [[ "${1:-}" == "dmg" || "${1:-}" == "appstore" ]]; then
    # Universal binary so the download runs on every Mac.
    ARCHS=(--arch arm64 --arch x86_64)
else
    ARCHS=()
fi
swift build -c release ${ARCHS[@]+"${ARCHS[@]}"} ${EXTRA[@]+"${EXTRA[@]}"}
BIN="$(swift build -c release ${ARCHS[@]+"${ARCHS[@]}"} ${EXTRA[@]+"${EXTRA[@]}"} --show-bin-path)/GlanceTranslate"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
cp Icon/AppIcon.icns "$APP/Contents/Resources/"
[[ "${1:-}" == "appstore" ]] && cp PrivacyInfo.xcprivacy "$APP/Contents/Resources/"
# Translations: Localization/translations/*.txt -> .lproj folders (see Localization/generate.py)
python3 Localization/generate.py
cp -R Localization/lproj/*.lproj "$APP/Contents/Resources/"
# Tell macOS which languages the app has.
PB=/usr/libexec/PlistBuddy
"$PB" -c "Add :CFBundleLocalizations array" "$APP/Contents/Info.plist"
i=0
while read -r lang; do "$PB" -c "Add :CFBundleLocalizations:$i string $lang" "$APP/Contents/Info.plist"; i=$((i+1)); done < Localization/languages.txt

"$PB" -c "Set :CFBundleIdentifier com.glancetranslate.app" "$APP/Contents/Info.plist"   # Info.plist holds an Xcode variable
if [[ "${1:-}" == "appstore" ]]; then
    # Own bundle id, so the App Store app and the direct app never share settings.
    BUNDLE_ID="${BUNDLE_ID:-tisobyn.GlanceTranslate}"
    "$PB" -c "Set :CFBundleIdentifier $BUNDLE_ID" "$APP/Contents/Info.plist"
fi

if [[ "${1:-}" == "appstore" && -n "${APPSTORE_SIGN_ID:-}" ]]; then
    TEAM_ID="${TEAM_ID:-T9ZCYF5F85}"
    # Real upload build: distribution certificate, provisioning profile, team id in the entitlements.
    [[ -n "${PROFILE:-}" ]] && cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
    ENT="build.noindex/appstore/AppStore.entitlements"
    cp AppStore.entitlements "$ENT"
    if [[ -n "${TEAM_ID:-}" ]]; then
        BID="$BUNDLE_ID"
        "$PB" -c "Add :com.apple.application-identifier string $TEAM_ID.$BID" "$ENT"
        "$PB" -c "Add :com.apple.developer.team-identifier string $TEAM_ID" "$ENT"
    fi
    codesign --force --options runtime --entitlements "$ENT" --sign "$APPSTORE_SIGN_ID" "$APP"
    echo "Built $APP"
    if [[ -n "${INSTALLER_ID:-}" ]]; then
        VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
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
if [[ "${1:-}" == "appstore" ]]; then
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
    VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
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
