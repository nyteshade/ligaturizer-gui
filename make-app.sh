#!/bin/bash
set -e

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$PROJECT_DIR/.build"
APP_NAME="Ligaturizer"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

echo "==> Building $APP_NAME..."
cd "$PROJECT_DIR"
swift build -c release --arch arm64
swift build -c release --arch x86_64 2>/dev/null || echo "    (x86_64 build skipped - running on Apple Silicon)"

# Create app bundle structure
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# Copy universal binary if both archs built, otherwise just arm64
ARM64_BIN="$BUILD_DIR/arm64-apple-macosx/release/LigaturizerGUI"
X86_BIN="$BUILD_DIR/x86_64-apple-macosx/release/LigaturizerGUI"
UNIVERSAL_BIN="$MACOS_DIR/$APP_NAME"

if [ -f "$ARM64_BIN" ] && [ -f "$X86_BIN" ]; then
    echo "==> Creating universal binary..."
    lipo -create "$ARM64_BIN" "$X86_BIN" -output "$UNIVERSAL_BIN"
elif [ -f "$ARM64_BIN" ]; then
    cp "$ARM64_BIN" "$UNIVERSAL_BIN"
else
    echo "ERROR: No binary found at $ARM64_BIN or $X86_BIN"
    exit 1
fi

chmod +x "$UNIVERSAL_BIN"

# Copy bundled resources
echo "==> Copying resources..."
cp -R "$PROJECT_DIR"/Sources/LigaturizerGUI/Resources/* "$RESOURCES_DIR/" 2>/dev/null || true

# Copy app icon
if [ -f "$PROJECT_DIR/Ligaturizer.icns" ]; then
    echo "    Copying app icon (icns)..."
    cp "$PROJECT_DIR/Ligaturizer.icns" "$RESOURCES_DIR/"
fi

# Copy SPM resource bundle (contains FiraCode fonts and Python scripts)
SPM_BUNDLE=$(find "$BUILD_DIR" -name "LigaturizerGUI_LigaturizerGUI.bundle" -path "*/release/*" -type d 2>/dev/null | head -1)
if [ -z "$SPM_BUNDLE" ]; then
    SPM_BUNDLE=$(find "$BUILD_DIR" -name "LigaturizerGUI_LigaturizerGUI.bundle" -type d 2>/dev/null | head -1)
fi
if [ -n "$SPM_BUNDLE" ] && [ -d "$SPM_BUNDLE" ]; then
    echo "    Copying from $SPM_BUNDLE"
    # Copy all files from the resource bundle to our Resources directory
    find "$SPM_BUNDLE" -type f | while read -r f; do
        rel="${f#$SPM_BUNDLE/}"
        target="$RESOURCES_DIR/$rel"
        mkdir -p "$(dirname "$target")"
        cp "$f" "$target"
    done
fi

# Create Info.plist
echo "==> Creating Info.plist..."
cat > "$CONTENTS/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Ligaturizer</string>
    <key>CFBundleIdentifier</key>
    <string>com.ligaturizer.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Ligaturizer</string>
    <key>CFBundleDisplayName</key>
    <string>Ligaturizer</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <false/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2024. MIT License.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>CFBundleIconFile</key>
    <string>Ligaturizer</string>
</dict>
</plist>
PLIST

# Create PkgInfo
echo "APPL????" > "$CONTENTS/PkgInfo"

echo ""
echo "==> App bundle created at: $APP_BUNDLE"
echo "    Open with: open '$APP_BUNDLE'"
echo ""
