#!/bin/bash
# Builds "Glance Translate.app" into ./build.noindex (".noindex" keeps Spotlight/Launchpad from listing a second copy)
#   ./build.sh           build and run from the project folder
#   ./build.sh build     build only, don't run
#   ./build.sh install   build and copy to /Applications (needed for the right-click Services menu)
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build.noindex/Glance Translate.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/GlanceTranslate "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
cp Icon/AppIcon.icns "$APP/Contents/Resources/"

# Sign with your Developer ID if SIGN_ID is set, otherwise ad-hoc.
codesign --force --sign "${SIGN_ID:--}" "$APP"
echo "Built $APP"

if [[ "${1:-}" == "install" ]]; then
    pkill -x GlanceTranslate || true
    rm -rf "/Applications/Glance Translate.app"
    cp -R "$APP" /Applications/
    /System/Library/CoreServices/pbs -update   # refresh the Services menu
    open "/Applications/Glance Translate.app"
    echo "Installed to /Applications"
elif [[ "${1:-}" == "build" ]]; then
    echo "Run:  open \"$APP\""
else
    pkill -x GlanceTranslate || true
    while pgrep -x GlanceTranslate >/dev/null; do sleep 0.1; done   # wait for the old copy to quit
    open "$APP"
    echo "Running $APP"
fi
