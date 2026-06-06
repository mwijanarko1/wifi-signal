#!/bin/bash
# Build Wi-Fi Signal + Radar macOS app

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

APP_NAME="WiFi Signal"
BUNDLE_ID="com.wifisignal.app"
BINARY_NAME="wifi-signal"

echo "🔧 Compiling..."
swiftc -o "$BINARY_NAME" \
    -parse-as-library \
    -framework CoreWLAN \
    -framework CoreLocation \
    -framework SwiftUI \
    -framework AppKit \
    WiFiSignal.swift

echo "📦 Creating .app bundle..."
APP_DIR="$SCRIPT_DIR/$APP_NAME.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

cp "$BINARY_NAME" "$APP_DIR/Contents/MacOS/$BINARY_NAME"
cp Info.plist "$APP_DIR/Contents/Info.plist"
echo "APPL????" > "$APP_DIR/Contents/PkgInfo"

# Ad-hoc sign the app so macOS recognizes it as a proper app for permissions
echo "🔏 Signing..."
codesign --force --deep --sign - "$APP_DIR" 2>&1

echo ""
echo "✅ Built: $APP_DIR"
echo ""
echo "Run with: open \"$APP_DIR\""
echo "   or:    $APP_DIR/Contents/MacOS/$BINARY_NAME"
