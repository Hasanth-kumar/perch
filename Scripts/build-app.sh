#!/bin/zsh
# Builds dist/Perch.app in release mode, signed for this Mac only.
set -e -o pipefail
cd "${0:A:h}/.."
build="${PERCH_BUILD_DIR:-.build}"
swift build -c release --product Perch --scratch-path "$build" 2>&1 | grep -v "search path"
binary="$(swift build -c release --product Perch --scratch-path "$build" --show-bin-path)/Perch"
app="dist/Perch.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$binary" "$app/Contents/MacOS/Perch"
cp App/Info.plist "$app/Contents/Info.plist"
Scripts/build-helper.sh "$app/Contents/Resources"
# Without a certificate this is an ad-hoc signature. Set PERCH_IDENTITY to use a real one.
codesign --force --options runtime --entitlements App/Perch.entitlements --sign "${PERCH_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
echo "Built $app"
