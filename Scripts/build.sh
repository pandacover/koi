#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == Darwin ]] || { echo "Packaging requires macOS and Xcode." >&2; exit 1; }
version=${STILL_VERSION:-0.1.0}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Expected a version like 0.1.0" >&2; exit 1; }
mkdir -p dist
work=$(mktemp -d "$PWD/dist/build.XXXXXX")
trap 'rm -rf "$work"' EXIT
app="$work/Still.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/Info.plist"
/usr/bin/plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
/usr/bin/plutil -replace CFBundleVersion -string "${GITHUB_RUN_NUMBER:-1}" "$app/Contents/Info.plist"
/usr/bin/plutil -lint "$app/Contents/Info.plist"

binary="$app/Contents/MacOS/Still"
if [[ ${1:-} == --universal ]]; then
    for arch in arm64 x86_64; do
        swift build -c release --product Still --arch "$arch"
        bin=$(swift build -c release --arch "$arch" --show-bin-path)
        cp "$bin/Still" "$work/Still-$arch"
    done
    xcrun lipo -create "$work/Still-arm64" "$work/Still-x86_64" -output "$binary"
    xcrun lipo "$binary" -verify_arch arm64 x86_64
else
    swift build -c release --product Still
    cp "$(swift build -c release --show-bin-path)/Still" "$binary"
fi
chmod +x "$binary"
swift Scripts/Icon.swift "$work/Still.iconset"
iconutil --convert icns "$work/Still.iconset" --output "$app/Contents/Resources/Still.icns"
codesign --force --options runtime --sign "${STILL_SIGN_IDENTITY:--}" "$app"
codesign --verify --strict --verbose "$app"
"$binary" --check-art
ditto -c -k --keepParent "$app" "$work/Still.zip"
if [[ -e dist/Still.app ]]; then mv dist/Still.app "$work/previous.app"; fi
mv "$app" dist/Still.app
mv "$work/Still.zip" dist/Still.zip
(cd dist && shasum -a 256 Still.zip > SHA256SUMS.txt)
echo "Created dist/Still.app and dist/Still.zip"
