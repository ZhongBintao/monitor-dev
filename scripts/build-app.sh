#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
swift build -c release
bin=$(swift build -c release --show-bin-path)
app=build/Inputscape.app
mkdir -p "$app/Contents/"{MacOS,Resources}
cp "$bin/Inputscape" "$app/Contents/MacOS/"
cp Sources/Inputscape/dashboard.html "$app/Contents/Resources/"
sed "s/__BUILD_NUMBER__/$(git rev-list --count HEAD)/" Packaging/Info.plist > "$app/Contents/Info.plist"
codesign --force --sign "${INPUTSCAPE_SIGN_ID:--}" "$app"
codesign --verify "$app"
if [[ ${1:-} != --no-open ]]; then open "$app"; fi
