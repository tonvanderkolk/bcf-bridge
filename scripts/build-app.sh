#!/bin/bash
# Bouwt "BCF Bridge.app" in de map build/.
# Met "install" erachter wordt de app ook naar /Applications gekopieerd en gestart:
#   scripts/build-app.sh install
# Met "release" wordt de app door Apple genotariseerd en komt er een zip voor GitHub Releases in build/:
#   scripts/build-app.sh release
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(cat VERSION)
APP="build/BCF Bridge.app"

echo "BCF Bridge $VERSION bouwen..."
# Apart bouwen voor Apple-chips en Intel, daarna samenvoegen tot één app
BINARIES=()
for ARCH in arm64 x86_64; do
    ARGS=(-c release --product BCFBridgeApp --triple "$ARCH-apple-macosx13.0" --scratch-path ".build/$ARCH")
    swift build "${ARGS[@]}"
    BINARIES+=("$(swift build "${ARGS[@]}" --show-bin-path)/BCFBridgeApp")
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/BCF Bridge"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>BCF Bridge</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>NSHumanReadableCopyright</key><string>© 2026 Ton van der Kolk, MIT License</string>
    <key>CFBundleIdentifier</key><string>nl.tonvanderkolk.bcf-bridge</string>
    <key>CFBundleName</key><string>BCF Bridge</string>
    <key>CFBundleDisplayName</key><string>BCF Bridge</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Ondertekenen met het Developer ID-certificaat uit de sleutelhanger. Zonder certificaat (anderen die
# zelf bouwen) ad hoc; dat is genoeg voor de eigen Mac.
SIGN_IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)}"
if [[ -n "$SIGN_IDENTITY" ]]; then
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
    [[ "${1:-}" != "release" ]] || { echo "Geen Developer ID-certificaat gevonden, release gestopt."; exit 1; }
    codesign --force --sign - "$APP"
fi
codesign --verify --strict "$APP"
echo "Klaar: $APP"

if [[ "${1:-}" == "install" ]]; then
    # Draaiende versie netjes afsluiten (zodat faders worden losgelaten)
    if pgrep -x "BCF Bridge" >/dev/null; then
        osascript -e 'quit app "BCF Bridge"' || true
        sleep 2
    fi
    rm -rf "/Applications/BCF Bridge.app"
    cp -R "$APP" /Applications/
    open "/Applications/BCF Bridge.app"
    echo "Geïnstalleerd in /Applications en gestart. Kijk rechtsboven in de menubalk."
fi

if [[ "${1:-}" == "release" ]]; then
    ZIP="build/BCF-Bridge-$VERSION.zip"
    rm -f "$ZIP"
    # Laten controleren door Apple, het bewijs in de app zetten en pas daarna de definitieve zip maken
    ditto -c -k --keepParent "$APP" "$ZIP"
    xcrun notarytool submit "$ZIP" --keychain-profile "${NOTARY_PROFILE:-roughstart}" --wait
    rm -f "$ZIP"
    xcrun stapler staple "$APP"
    spctl -a -vv -t exec "$APP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    echo "Release-zip: $ZIP"
fi
