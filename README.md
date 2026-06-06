# Wi-Fi Signal Monitor

A native macOS utility that shows live Wi-Fi signal metrics and a real-time radar display.

## Features

- **Signal tab** — RSSI, SNR, channel, PHY mode, data rate, noise floor, security
- **Radar tab** — animated radar screen with rotating sweep, AP detection blip, signal history graph
- Dark-themed native UI with floating window (always on top)
- Live updates every 1 second

## Build & Run

```bash
./build.sh
open "WiFi Signal.app"
```

Or build manually:

```bash
swiftc -o wifi-signal \
    -parse-as-library \
    -framework CoreWLAN \
    -framework SwiftUI \
    -framework AppKit \
    WiFiSignal.swift
```

## Requirements

- macOS 14.0+
- Wi-Fi hardware
