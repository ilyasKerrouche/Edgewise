#!/bin/bash
# Builds build/Edgewise.app for this Mac. Needs only the Xcode Command Line Tools.
#   CONFIG=debug ./scripts/build-app.sh   much faster, while developing
#   ./scripts/build-app.sh --release      also makes the zip to publish, for Apple silicon and Intel
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="0.1.0"
ARCHS=("$(uname -m)")
if [[ "${1:-}" == "--release" ]]; then ARCHS=(arm64 x86_64); fi

BINARIES=()
for ARCH in "${ARCHS[@]}"; do
  BUILD=(swift build -c "${CONFIG:-release}" --arch "$ARCH" --scratch-path ".build/app-$ARCH" --product Edgewise)
  "${BUILD[@]}"
  BINARIES+=("$("${BUILD[@]}" --show-bin-path)/Edgewise")
done

# Assemble and sign outside the project: in a folder synced by iCloud, macOS keeps adding
# metadata to the files, which makes signing fail at random.
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Edgewise.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/Edgewise"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>io.github.ilyaskerrouche.edgewise</string>
  <key>CFBundleName</key><string>Edgewise</string>
  <key>CFBundleExecutable</key><string>Edgewise</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>it</string></array>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
xattr -cr "$APP"
# The hardened runtime stops other programs from loading code into the app to borrow its permission.
# Set SIGN_IDENTITY to a certificate name to keep the Accessibility permission across rebuilds.
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$APP"
codesign --verify --strict "$APP"

mkdir -p build
rm -rf build/Edgewise.app
ditto "$APP" build/Edgewise.app
echo "Built build/Edgewise.app"

if [[ "${1:-}" == "--release" ]]; then
  mkdir -p dist
  ditto -c -k --keepParent "$APP" "dist/Edgewise-$VERSION.zip"
  (cd dist && shasum -a 256 "Edgewise-$VERSION.zip" > "Edgewise-$VERSION.zip.sha256")
  echo "Built dist/Edgewise-$VERSION.zip"
fi
