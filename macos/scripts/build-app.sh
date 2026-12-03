#!/bin/bash
# Build Recess.app — chỉ cần Command Line Tools (swiftc), không cần Xcode.
# Usage: ./scripts/build-app.sh [version]   (CI truyền tag version vào)
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="Recess"
VERSION="${1:-0.2.4}"
APP_BUNDLE="build/$APP_NAME.app"
SRC="Sources/Recess"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "Resources/$APP_NAME.icns" "$APP_BUNDLE/Contents/Resources/"

# Detect arch và set đúng deployment target để app chạy được trên macOS 13+
# Build cả 2 kiến trúc rồi gộp thành universal binary (Apple Silicon + Intel).
BIN_DIR="build/bin"
mkdir -p "$BIN_DIR"
for ARCH in arm64 x86_64; do
    swiftc -O -target "${ARCH}-apple-macos13.0" \
        -o "$BIN_DIR/$APP_NAME-$ARCH" \
        "$SRC"/*.swift \
        -framework SwiftUI -framework AppKit -framework CoreGraphics -framework QuartzCore
done
lipo -create "$BIN_DIR/$APP_NAME-arm64" "$BIN_DIR/$APP_NAME-x86_64" \
    -output "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

cat > "$APP_BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>com.local.recess</string>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleIconFile</key><string>Recess</string>
    <key>CFBundleIconName</key><string>Recess</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

# Ký ad-hoc sau khi đã có đủ Info.plist + Resources: thiếu bước này Gatekeeper
# báo "Recess is damaged and can't be opened" (binary linker-signed nhưng
# resources không được seal). App vẫn chưa notarize nên lần đầu mở có thể
# cần xattr -dr com.apple.quarantine hoặc Open Anyway trong System Settings.
codesign --force --sign - "$APP_BUNDLE"

echo "Built: $APP_BUNDLE (v$VERSION)"
echo "Run: open $APP_BUNDLE"
