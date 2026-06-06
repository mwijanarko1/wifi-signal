#!/bin/bash
# Wi-Fi Signal + Radar Launcher

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_BUNDLE="$SCRIPT_DIR/WiFi Signal.app"
BINARY="$APP_BUNDLE/Contents/MacOS/wifi-signal"

if [ ! -f "$BINARY" ]; then
    echo "📡 Building Wi-Fi Signal + Radar app..."
    cd "$SCRIPT_DIR"
    swiftc -o wifi-signal \
        -parse-as-library \
        -framework CoreWLAN \
        -framework CoreLocation \
        -framework SwiftUI \
        -framework AppKit \
        WiFiSignal.swift

    echo "📦 Packaging..."
    rm -rf "$APP_BUNDLE"
    mkdir -p "$APP_BUNDLE/Contents/MacOS"
    cp wifi-signal "$APP_BUNDLE/Contents/MacOS/wifi-signal"
    cp Info.plist "$APP_BUNDLE/Contents/Info.plist"
    echo "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"
    codesign --force --deep --sign - "$APP_BUNDLE" 2>/dev/null
    echo "✅ Built"
fi

echo "📡 Opening Wi-Fi Signal..."
open "$APP_BUNDLE"
