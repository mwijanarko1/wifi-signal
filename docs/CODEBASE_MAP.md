---
last_mapped: 2026-06-06T16:35:00Z
---

# Codebase Map — Wi-Fi Signal Monitor

## System Overview

A native macOS desktop utility that displays live Wi-Fi signal metrics and a real-time radar-style signal visualisation. Built with SwiftUI + CoreWLAN, targeting macOS 14.0+.

## Directory Guide

| Path | Purpose |
|------|---------|
| `WiFiSignal.swift` | Single-source app (~900 lines). All views, models, helpers, and app entry point. |
| `build.sh` | Compiles Swift source, packages into `.app` bundle, ad-hoc codesigns. |
| `wifi-signal.sh` | Launcher — builds if needed, runs the `.app` bundle via `open`. |
| `Info.plist` | Bundle metadata (`CFBundleExecutable`, `CFBundleIdentifier`, etc.). |
| `README.md` | Project overview and build instructions. |
| `.gitignore` | Ignores build artifacts (`wifi-signal`, `WiFi Signal.app`, `*.bak`). |
| `docs/CODEBASE_MAP.md` | This file — project structure and navigation guide. |

## Entry Point

`WiFiSignalApp` (`@main` struct, bottom of `WiFiSignal.swift`) — SwiftUI `App` with a single `WindowGroup` presenting `ContentView`.

## Major Modules (all in WiFiSignal.swift)

### Data Layer

- **`WiFiInfo`** — Value struct holding RSSI, noise, SNR, channel, rate, security, PHY mode, band. Computed `signalQuality`, `signalBars`, `signalLabel`, `signalColor`.
- **`RadarBlip`** — Value struct for a single historical RSSI reading. Tracks time, computes fading `opacity` based on age.
- **`WiFiMonitor`** — `@MainActor ObservableObject`. Polls `CWWiFiClient` every 1s, updates `@Published info` and `@Published blips` (ring buffer of last 60 readings).

### View Layer

| View | File Line | Purpose |
|------|-----------|---------|
| `SignalRingView` | ~207 | Circular signal quality gauge (0-100%), gradient stroke, percentage at center. |
| `InfoRow` | ~254 | Label + value row with optional SF Symbol icon. |
| `SignalView` | ~277 | **Tab 1** — Card with ring + RSSI/SNR numbers, details grid (channel, PHY, rate, noise, security, interface). |
| `RadarScreenView` | ~385 | **Radar display** — Animated sweep line, range rings, AP blip at 70° (upper-right), historical trail, "LAPTOP" center label. |
| `SweepShape` | ~616 | `Shape` for the radar sweep glow wedge (20° arc). |
| `SignalHistoryGraph` | ~627 | Line chart of RSSI over last 40s with gradient fill and axis labels. |
| `RadarView` | ~738 | **Tab 2** — Radar screen + metric bar (RSSI/SNR/CH/RATE/QUAL) + history graph + band info. |
| `ContentView` | ~843 | **Root** — Tab bar (Signal / Radar), floating window config. |

### Helpers

| Function | Line | Purpose |
|----------|------|---------|
| `securityString(CWSecurity) -> String` | ~156 | Maps security enum raw value to human-readable name. |
| `phyModeString(Int) -> String` | ~176 | Maps PHY mode raw value to 802.11 standard name. |

### Color Palette (Color extensions)

Defined at top of file (~line 6). All custom colors prefixed with `Color.`:

- `radarBg`, `radarBg2`, `radarGrid`, `radarDim`, `radarMid`, `radarBright`
- `signalExcellent`, `signalGood`, `signalFair`, `signalWeak`, `signalDead`
- `textPrimary`, `textSecondary`, `textTertiary`
- `accentBlue`, `panelBg`, `panelBorder`

## Key Workflows

### App Launch
1. `@main` → `WiFiSignalApp` → `ContentView` (tab bar)
2. `ContentView.onAppear` configures floating window (always-on-top, hidden title bar, non-resizable)
3. Each tab creates its own `@StateObject WiFiMonitor` which starts polling immediately

### Signal Tab
- `WiFiMonitor.refresh()` queries `CWInterface` for current RSSI, noise, channel, rate, security, PHY mode
- Views update reactively via `@Published var info`
- Updates every 1 second via repeating `Timer`

### Radar Tab
- Same `WiFiMonitor` data source
- `RadarScreenView` runs two `Timer`s:
  - Sweep animation (0.02s tick, +1° per tick)
  - Blip pulse (1s, random scale 0.5–1.0)
- Historical blips stored in ring buffer, rendered as fading dots with opacity based on age
- AP blip fixed at 70° (upper-right quadrant), distance proportional to signal strength

### Build Pipeline
- `build.sh`: `swiftc` → binary → `.app` bundle → `codesign --adhoc`
- No Xcode required

## Known Risks

- **SSID / BSSID unavailable** — macOS Sequoia privacy restrictions block access without Location Services entitlement. All scan methods return nil identifiers.
- **No magnetometer on this Mac** — Heading detection returns false, so radar uses a fixed 70° angle rather than real directional data.
- **Single-file codebase** — `WiFiSignal.swift` is ~900 lines. Could benefit from splitting into separate files as features grow.
- **No error recovery** — If `CWInterface` is nil or Wi-Fi is off, the app shows a static "Not Active" state but doesn't retry or surface detailed errors.
