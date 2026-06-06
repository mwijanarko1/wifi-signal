import SwiftUI
import CoreWLAN
import AppKit
import Foundation

// MARK: - Color Palette

extension Color {
    static let radarBg = Color(red: 0.02, green: 0.04, blue: 0.02)
    static let radarBg2 = Color(red: 0.04, green: 0.07, blue: 0.04)
    static let radarGrid = Color(red: 0.06, green: 0.35, blue: 0.12)
    static let radarDim = Color(red: 0.08, green: 0.50, blue: 0.16)
    static let radarMid = Color(red: 0.12, green: 0.75, blue: 0.25)
    static let radarBright = Color(red: 0.18, green: 0.95, blue: 0.32)
    static let radarGlow = Color(red: 0.10, green: 0.80, blue: 0.20)
    static let signalExcellent = Color(red: 0.15, green: 0.85, blue: 0.35)
    static let signalGood = Color(red: 0.30, green: 0.75, blue: 0.15)
    static let signalFair = Color(red: 0.90, green: 0.75, blue: 0.10)
    static let signalWeak = Color(red: 0.95, green: 0.45, blue: 0.10)
    static let signalDead = Color(red: 0.85, green: 0.15, blue: 0.10)
    static let panelBg = Color(red: 0.06, green: 0.08, blue: 0.07)
    static let panelBorder = Color(red: 0.12, green: 0.18, blue: 0.14)
    static let textPrimary = Color(red: 0.85, green: 0.90, blue: 0.87)
    static let textSecondary = Color(red: 0.45, green: 0.55, blue: 0.50)
    static let textTertiary = Color(red: 0.30, green: 0.40, blue: 0.35)
    static let accentBlue = Color(red: 0.15, green: 0.55, blue: 0.85)
}

// MARK: - Layout Tokens

enum AppLayout {
    static let contentTop: CGFloat = 12
    static let contentGutter: CGFloat = 20
    static let cardInset: CGFloat = 16
    static let footerVertical: CGFloat = 8
}

// MARK: - Wi-Fi Data Model

struct WiFiInfo {
    var rssi: Int = 0
    var noise: Int = 0
    var snr: Int { max(0, rssi - noise) }
    var transmitRate: Double = 0
    var channelNumber: Int = 0
    var channelWidth: Int = 20
    var channelBand: String = "2 GHz"
    var security: String = "Unknown"
    var phyMode: String = "Unknown"
    var interfaceName: String = "en0"
    var active: Bool = false

    var signalQuality: Double {
        let clamped = max(-100.0, min(-30.0, Double(rssi)))
        return (clamped + 100.0) / 70.0
    }

    var signalBars: Int {
        let q = signalQuality
        if q > 0.85 { return 4 }
        if q > 0.65 { return 3 }
        if q > 0.45 { return 2 }
        if q > 0.25 { return 1 }
        return 0
    }

    var signalLabel: String {
        switch signalBars {
        case 4: return "Excellent"
        case 3: return "Good"
        case 2: return "Fair"
        case 1: return "Weak"
        default: return "Very Poor"
        }
    }

    var signalColor: Color {
        switch signalBars {
        case 4: return Color.signalExcellent
        case 3: return Color.signalGood
        case 2: return Color.signalFair
        case 1: return Color.signalWeak
        default: return Color.signalDead
        }
    }
}

// MARK: - Radar Blip

struct RadarBlip: Identifiable {
    let id = UUID()
    let rssi: Int
    let time: Date
    var age: Double { Date().timeIntervalSince(time) }
    var opacity: Double { max(0.15, 1.0 - age / 12.0) }
}

// MARK: - Wi-Fi Monitor

@MainActor
class WiFiMonitor: ObservableObject {
    @Published var info = WiFiInfo()
    @Published var blips: [RadarBlip] = []
    private var timer: Timer?
    private let client: CWWiFiClient

    init() {
        self.client = CWWiFiClient.shared()
        refresh()
        startPolling()
    }

    func startPolling() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    func refresh() {
        guard let iface = client.interface() else {
            info = WiFiInfo(active: false)
            return
        }
        guard iface.powerOn() else {
            info = WiFiInfo(active: false)
            return
        }

        let rssi = iface.rssiValue()
        let noise = iface.noiseMeasurement()
        let txRate = iface.transmitRate()
        let secVal = iface.security()
        let phyRaw = iface.activePHYMode()
        let security = securityString(secVal)
        let phyModeStr = phyModeString(phyRaw.rawValue)

        var chNum = 0
        var width = 20
        var band = "5 GHz"
        if let ch = iface.wlanChannel() {
            chNum = ch.channelNumber
            switch ch.channelWidth {
            case .width20MHz: width = 20
            case .width40MHz: width = 40
            case .width80MHz: width = 80
            case .width160MHz: width = 160
            default: width = 20
            }
            switch ch.channelBand {
            case .band2GHz: band = "2.4 GHz"
            case .band5GHz: band = "5 GHz"
            case .band6GHz: band = "6 GHz"
            default:
                if chNum <= 13 { band = "2.4 GHz" }
                else { band = "5 GHz" }
            }
        }

        info = WiFiInfo(
            rssi: rssi, noise: noise, transmitRate: txRate,
            channelNumber: chNum, channelWidth: width, channelBand: band,
            security: security, phyMode: phyModeStr,
            interfaceName: iface.interfaceName ?? "en0", active: true
        )

        blips.append(RadarBlip(rssi: rssi, time: Date()))
        if blips.count > 60 { blips.removeFirst(blips.count - 60) }
    }

    deinit { timer?.invalidate() }
}

// MARK: - Helpers

func securityString(_ sec: CWSecurity) -> String {
    switch sec.rawValue {
    case 0: return "Open"
    case 1: return "WEP"
    case 2: return "WPA Personal"
    case 3: return "WPA/WPA2 Personal"
    case 4: return "WPA2 Personal"
    case 5: return "Personal"
    case 6: return "Dynamic WEP"
    case 7: return "WPA Enterprise"
    case 8: return "WPA/WPA2 Enterprise"
    case 9: return "WPA2 Enterprise"
    case 10: return "Enterprise"
    case 11: return "WPA3 Personal"
    case 12: return "WPA3 Enterprise"
    case 13: return "WPA2/WPA3 Personal"
    case 14: return "OWE"
    case 15: return "OWE Transition"
    default: return "Unknown"
    }
}

func phyModeString(_ mode: Int) -> String {
    switch mode {
    case 0: return "None"
    case 1: return "802.11a"
    case 2: return "802.11b"
    case 3: return "802.11g"
    case 4: return "802.11n"
    case 5: return "802.11ac"
    case 6: return "802.11ax"
    case 7: return "802.11be"
    default: return "802.11?"
    }
}

// MARK: - Signal Quality Ring

struct SignalRingView: View {
    let quality: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.radarBg2, lineWidth: 10)
                .overlay(
                    Circle()
                        .stroke(Color.radarGrid, lineWidth: 0.5)
                )
            Circle()
                .trim(from: 0, to: quality)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [
                            Color.radarDim, Color.radarBright, Color.signalExcellent, Color.radarBright
                        ]),
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.3), value: quality)
                .shadow(color: Color.radarBright.opacity(0.2), radius: 4)

            Text("\(Int(quality * 100))%")
                    .font(.system(.title2, design: .monospaced))
                    .fontWeight(.bold)
                    .foregroundStyle(Color.textPrimary)
        }.frame(width: 90, height: 90)
    }

}

// MARK: - Info Row

struct InfoRow: View {
    let label: String
    let value: String
    var icon: String? = nil
    var valueColor: Color? = nil

    var body: some View {
        HStack(spacing: 8) {
            if let icon = icon {
                Image(systemName: icon)
                    .foregroundStyle(Color.textTertiary)
                    .frame(width: 16)
            }
            Text(label)
                .foregroundStyle(Color.textSecondary)
                .font(.system(.body, design: .monospaced))
            Spacer()
            Text(value)
                .font(.system(.body, design: .monospaced))
                .fontWeight(.medium)
                .foregroundStyle(valueColor ?? Color.textPrimary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Signal View (Tab 1)

struct SignalView: View {
    @StateObject private var monitor = WiFiMonitor()

    var body: some View {
        VStack(spacing: 0) {
            if monitor.info.active {
                VStack(spacing: 16) {
                    // Top section: ring + key numbers
                    HStack(spacing: 24) {
                        SignalRingView(quality: monitor.info.signalQuality)

                        VStack(alignment: .leading, spacing: 8) {
                            Text(monitor.info.signalLabel)
                                .font(.title2)
                                .fontWeight(.bold)
                                .foregroundStyle(monitor.info.signalColor)

                            HStack(spacing: 16) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("RSSI").font(.caption2).foregroundStyle(Color.textTertiary)
                                    Text("\(monitor.info.rssi) dBm")
                                        .font(.system(.title3, design: .monospaced))
                                        .foregroundStyle(monitor.info.signalColor)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("SNR").font(.caption2).foregroundStyle(Color.textTertiary)
                                    HStack(spacing: 4) {
                                        Circle()
                                            .fill(monitor.info.snr > 30 ? Color.signalExcellent : monitor.info.snr > 20 ? Color.signalFair : Color.signalDead)
                                            .frame(width: 8, height: 8)
                                        Text("\(monitor.info.snr) dB")
                                            .font(.system(.title3, design: .monospaced))
                                            .foregroundStyle(Color.textPrimary)
                                    }
                                }
                            }
                        }
                    }
.padding(AppLayout.cardInset)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.radarBg2)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.panelBorder, lineWidth: 1)
                            )
                    )

                    Divider()
                        .background(Color.radarGrid)

                    // Details
                    VStack(spacing: 5) {
                        InfoRow(label: "Channel", value: "\(monitor.info.channelNumber)  ·  \(monitor.info.channelBand)  ·  \(monitor.info.channelWidth) MHz", icon: "antenna.radiowaves.left.and.right")
                        InfoRow(label: "PHY Mode", value: monitor.info.phyMode, icon: "wave.3.right", valueColor: Color.accentBlue)
                        InfoRow(label: "Data Rate", value: String(format: "%.0f Mbps", monitor.info.transmitRate), icon: "arrow.up.arrow.down", valueColor: Color.signalExcellent)
                        InfoRow(label: "Noise Floor", value: "\(monitor.info.noise) dBm", icon: "speaker.wave.2")
                        InfoRow(label: "Security", value: monitor.info.security, icon: "lock.shield", valueColor: Color.signalFair)
                        InfoRow(label: "Interface", value: monitor.info.interfaceName, icon: "network")

                        Divider()
                            .background(Color.radarGrid)
                            .padding(.vertical, 4)

                        InfoRow(label: "Tx Rate", value: String(format: "%.0f Mbps", monitor.info.transmitRate), icon: "arrow.up.arrow.down", valueColor: Color.radarBright)
                    }
                    .padding(.bottom, 12)
                }
                .padding(.horizontal, AppLayout.contentGutter)
                .padding(.top, AppLayout.contentTop)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 44))
                        .foregroundStyle(Color.signalDead)
                    Text("Wi-Fi Not Active")
                        .font(.title3)
                        .foregroundStyle(Color.textSecondary)
                }
                .padding(44)
            }

            Divider().background(Color.radarGrid)

            HStack {
                HStack(spacing: 4) {
                    Circle().fill(Color.radarBright).frame(width: 6, height: 6)
                    Text("Live 1s").font(.caption2).foregroundStyle(Color.textTertiary)
                }
                Spacer()
                Button("Refresh") { monitor.refresh() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(Color.radarMid)
            }
            .padding(.horizontal, AppLayout.contentGutter)
            .padding(.vertical, AppLayout.footerVertical)
            .background(Color.radarBg2)
        }
        .background(Color.panelBg)
    }
}

// MARK: - Radar Screen View

struct RadarScreenView: View {
    let rssi: Int
    let blips: [RadarBlip]
    let active: Bool

    @State private var sweepAngle: Double = 0
    @State private var pulseScale: CGFloat = 1.0
    @State private var sweepTimer: Timer?
    @State private var pulseTimer: Timer?

    // AP is at a fixed screen-side angle. SwiftUI's Y axis points downward,
    // so -70° places it upper-right while preserving left/right orientation.
    private let apFixedAngle: Double = -70.0

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let r = size / 2 - 8

            ZStack {
                // ---- Background ----
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.radarBg)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.radarGrid, lineWidth: 1))

                // ---- Range rings ----
                ForEach(0..<4) { i in
                    let rw = r * CGFloat(i + 1) / 4.0
                    Circle()
                        .stroke(Color.radarGrid, lineWidth: i == 3 ? 1 : 0.5)
                        .frame(width: rw * 2, height: rw * 2)
                        .position(c)
                }

                // ---- Crosshairs ----
                Path { path in
                    path.move(to: CGPoint(x: c.x - r, y: c.y))
                    path.addLine(to: CGPoint(x: c.x + r, y: c.y))
                    path.move(to: CGPoint(x: c.x, y: c.y - r))
                    path.addLine(to: CGPoint(x: c.x, y: c.y + r))
                }
                .stroke(Color.radarGrid.opacity(0.3), lineWidth: 0.5)

                // ---- Angle ticks ----
                ForEach(0..<36) { i in
                    let angle = Double(i) * 10.0
                    let innerR = r * 0.95
                    let major = i % 9 == 0
                    Rectangle()
                        .fill(major ? Color.radarDim : Color.radarGrid)
                        .frame(width: major ? 2 : 0.5, height: major ? 8 : 3)
                        .position(
                            x: c.x + innerR * cos(CGFloat(angle * .pi / 180)),
                            y: c.y + innerR * sin(CGFloat(angle * .pi / 180))
                        )
                        .rotationEffect(.degrees(angle), anchor: .center)
                }

                // ---- Sweep glow & line ----
                if active {
                    SweepShape(angle: sweepAngle, spread: 42)
                        .fill(AngularGradient(
                            gradient: Gradient(colors: [
                                .clear,
                                Color.radarBright.opacity(0.025),
                                Color.radarBright.opacity(0.09),
                                Color.radarBright.opacity(0.20)
                            ]),
                            center: .center,
                            startAngle: .degrees(sweepAngle - 42),
                            endAngle: .degrees(sweepAngle)
                        ))
                        .frame(width: size, height: size)
                        .position(c)

                    Path { path in
                        path.move(to: c)
                        path.addLine(to: CGPoint(
                            x: c.x + r * cos(CGFloat(sweepAngle * .pi / 180)),
                            y: c.y + r * sin(CGFloat(sweepAngle * .pi / 180))
                        ))
                    }
                    .stroke(Color.radarBright.opacity(0.55), lineWidth: 1.1)
                }

                // ---- AP historical trail (fading) ----
                ForEach(Array(blips.suffix(50).enumerated()), id: \.element.id) { idx, blip in
                    let d = distanceForRSSI(blip.rssi, radius: r)
                    let a = Double(idx * 7 % 360)
                    let op = blip.opacity * 0.35
                    let sz: CGFloat = max(2, 3.5 * CGFloat(blip.opacity))
                    Circle()
                        .fill(Color.radarMid.opacity(op))
                        .frame(width: sz, height: sz)
                        .position(
                            x: c.x + d * cos(CGFloat(a)),
                            y: c.y + d * sin(CGFloat(a))
                        )
                }

                // ---- AP target blip (fixed screen-side upper-right) ----
                if active {
                    let apDist = distanceForRSSI(rssi, radius: r)
                    let apRad = apFixedAngle * .pi / 180.0
                    let apPos = CGPoint(
                        x: c.x + apDist * cos(CGFloat(apRad)),
                        y: c.y + apDist * sin(CGFloat(apRad))
                    )

                    // Connector line from center to AP
                    Path { path in
                        path.move(to: c)
                        path.addLine(to: apPos)
                    }
                    .stroke(Color.radarMid.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                    // AP outer glow ring
                    Circle()
                        .stroke(Color.radarBright.opacity(0.3 * pulseScale), lineWidth: 2)
                        .frame(width: 26 * pulseScale, height: 26 * pulseScale)
                        .position(apPos)
                        .shadow(color: Color.radarBright.opacity(0.3), radius: 6)

                    // AP inner dot
                    Circle()
                        .fill(Color.radarBright)
                        .frame(width: 10, height: 10)
                        .position(apPos)
                        .shadow(color: Color.radarBright.opacity(0.6), radius: 8)

                    // AP label
                    Text("AP")
                        .font(.system(size: 7, design: .monospaced))
                        .fontWeight(.bold)
                        .foregroundStyle(Color.radarBright)
                        .position(apPos)
                        .offset(y: 14)
                }

                // ---- LAPTOP at center ----
                VStack(spacing: 2) {
                    Image(systemName: "laptopbook")
                        .font(.system(size: 22))
                        .foregroundStyle(Color.textPrimary)
                    Text("LAPTOP")
                        .font(.system(size: 7, design: .monospaced))
                        .fontWeight(.bold)
                        .foregroundStyle(Color.textSecondary)
                }
                .position(c)

                // Corner labels
                VStack {
                    HStack {
                        Text("-30")
                            .font(.system(size: 7, design: .monospaced))
                            .foregroundStyle(Color.radarGrid)
                        Spacer()
                        Text("-90")
                            .font(.system(size: 7, design: .monospaced))
                            .foregroundStyle(Color.radarGrid)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 2)
                    Spacer()
                    HStack {
                        Text("dBm")
                            .font(.system(size: 6, design: .monospaced))
                            .foregroundStyle(Color.radarGrid)
                            .padding(.leading, 4)
                        Spacer()
                    }
                    .padding(.bottom, 2)
                }

                // NO SIGNAL overlay
                if !active {
                    VStack(spacing: 8) {
                        Image(systemName: "wifi.slash")
                            .font(.system(size: 28))
                            .foregroundStyle(Color.signalDead)
                        Text("NO SIGNAL")
                            .font(.system(.title3, design: .monospaced))
                            .fontWeight(.bold)
                            .foregroundStyle(Color.signalDead.opacity(0.7))
                    }
                    .position(c)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .onAppear {
            startAnimations()
        }
        .onDisappear {
            stopAnimations()
        }
        .onChange(of: active) { _, newActive in
            if newActive { startAnimations() } else { stopAnimations() }
        }
    }

    func startAnimations() {
        stopAnimations()
        guard active else { return }

        // One 50Hz timer for sweep (down from two 50Hz + one 1Hz leaky timers)
        sweepTimer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { _ in
            sweepAngle = (sweepAngle + 1).truncatingRemainder(dividingBy: 360)
        }

        pulseTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            withAnimation(.easeInOut(duration: 1.0)) {
                pulseScale = 0.5 + Double.random(in: 0...0.5)
            }
        }
    }

    func stopAnimations() {
        sweepTimer?.invalidate()
        sweepTimer = nil
        pulseTimer?.invalidate()
        pulseTimer = nil
    }

    /// RSSI → distance from center. Stronger signal = closer to laptop.
    func distanceForRSSI(_ rssi: Int, radius: CGFloat) -> CGFloat {
        let clamped = max(-95, min(-30, Double(rssi)))
        let normalized = (clamped + 95) / 65.0
        // Invert so stronger signal is closer to center
        return radius * CGFloat(0.08 + (1.0 - normalized) * 0.82)
    }
}
// MARK: - Sweep Shape

struct SweepShape: Shape {
    let angle: Double
    let spread: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        p.move(to: center)
        p.addArc(center: center,
                 radius: radius,
                 startAngle: .degrees(angle - spread),
                 endAngle: .degrees(angle),
                 clockwise: false)
        p.closeSubpath()
        return p
    }
}

// MARK: - Signal History Graph

struct SignalHistoryGraph: View {
    let blips: [RadarBlip]

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let w = geo.size.width
            let recent = blips.suffix(40)
            let enough = recent.count > 1

            ZStack {
                // Background grid
                if enough {
                    // Horizontal grid lines
                    ForEach(0..<4) { i in
                        let y = h * CGFloat(i) / 3
                        Rectangle()
                            .fill(Color.radarGrid.opacity(0.3))
                            .frame(height: 0.5)
                            .position(x: w / 2, y: y)
                    }
                }

                if enough {
                    let minR = recent.map(\.rssi).min() ?? -90
                    let maxR = recent.map(\.rssi).max() ?? -30
                    let range = max(1, maxR - minR)

                    // Area fill
                    Path { path in
                        for (i, blip) in recent.enumerated() {
                            let x = w * CGFloat(i) / CGFloat(recent.count - 1)
                            let y = h * CGFloat(maxR - blip.rssi) / CGFloat(range)
                            if i == 0 { path.move(to: CGPoint(x: x, y: h)) }
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                        path.addLine(to: CGPoint(x: w, y: h))
                        path.closeSubpath()
                    }
                    .fill(LinearGradient(
                        gradient: Gradient(colors: [Color.radarBright.opacity(0.2), Color.radarBright.opacity(0.02)]),
                        startPoint: .top,
                        endPoint: .bottom
                    ))

                    // Line
                    Path { path in
                        for (i, blip) in recent.enumerated() {
                            let x = w * CGFloat(i) / CGFloat(recent.count - 1)
                            let y = h * CGFloat(maxR - blip.rssi) / CGFloat(range)
                            if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                            else { path.addLine(to: CGPoint(x: x, y: y)) }
                        }
                    }
                    .stroke(Color.radarBright, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    .shadow(color: Color.radarBright.opacity(0.3), radius: 2)

                    // Axis labels
                    VStack {
                        Text("\(maxR)")
                            .font(.system(size: 7, design: .monospaced))
                            .foregroundStyle(Color.radarDim)
                        Spacer()
                        Text("\(minR)")
                            .font(.system(size: 7, design: .monospaced))
                            .foregroundStyle(Color.radarDim)
                    }
                    .offset(x: -18)

                    Text("dBm")
                        .font(.system(size: 6, design: .monospaced))
                        .foregroundStyle(Color.radarGrid)
                        .offset(x: -22, y: h / 2 - 4)

                } else {
                    Text("Collecting signal data...")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(Color.textTertiary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: 60)
    }
}

// MARK: - Radar View (Tab 2)

struct RadarView: View {
    @StateObject private var monitor = WiFiMonitor()

    var body: some View {
        VStack(spacing: 0) {
            // Radar screen
            RadarScreenView(
                rssi: monitor.info.rssi,
                blips: monitor.blips,
                active: monitor.info.active
            )
            .padding(.horizontal, AppLayout.contentGutter)
            .padding(.top, AppLayout.contentTop)
            .padding(.bottom, 12)
            .frame(height: 250 + AppLayout.contentTop)

            if monitor.info.active {
                // Signal history
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("SIGNAL HISTORY")
                            .font(.system(size: 9, design: .monospaced))
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.radarDim)
                        Text("(last 40s)")
                            .font(.system(size: 8, design: .monospaced))
                            .foregroundStyle(Color.radarGrid)
                    }
                    .padding(.leading, 24)
                    SignalHistoryGraph(blips: monitor.blips)
                        .padding(.leading, 28)
                }
                .padding(.horizontal, AppLayout.contentGutter)
                .padding(.vertical, 8)

                Divider().background(Color.radarGrid).padding(.horizontal, AppLayout.contentGutter)

                HStack {
                    HStack(spacing: 4) {
                        Circle().fill(Color.radarBright).frame(width: 6, height: 6)
                        Text("Scanning 1s").font(.caption2).foregroundStyle(Color.textTertiary)
                    }
                    Spacer()
                    Button("Refresh") { monitor.refresh() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(Color.radarMid)
                }
                .padding(.horizontal, AppLayout.contentGutter)
                .padding(.vertical, AppLayout.footerVertical)
                .background(Color.radarBg2)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "wifi.slash").font(.system(size: 44)).foregroundStyle(Color.signalDead)
                    Text("Wi-Fi Not Active").font(.title3).foregroundStyle(Color.textSecondary)
                }
                .padding(44)
            }
        }
        .background(Color.panelBg)
    }

    func radarMetric(label: String, value: String, color: Color) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.system(size: 8, design: .monospaced))
                .foregroundStyle(Color.textTertiary)
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .fontWeight(.bold)
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Speedtest Monitor

@MainActor
class SpeedtestMonitor: ObservableObject {
    enum State: Equatable {
        case idle
        case running
        case done(ping: Double, download: Double, upload: Double)
        case failed(String)

        var isIdle: Bool {
            if case .idle = self { return true }
            return false
        }

        var isDone: Bool {
            if case .done = self { return true }
            return false
        }

        var isRunning: Bool {
            if case .running = self { return true }
            return false
        }
    }

    @Published var state: State = .idle
    @Published var liveOutput: String = ""
    @Published var progress: Double = 0

    private var process: Process?
    private var progressTimer: Timer?
    private var startedAt = Date()

    func start() {
        state = .running
        liveOutput = ""
        progress = 0.02
        startedAt = Date()
        startProgressTimer()

        let task = Process()
        // Use direct --simple mode for reliability. It performs the real Ookla speedtest
        // and avoids script(1) pseudo-terminal hangs from app launches.
        task.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/speedtest-cli")
        task.arguments = ["--simple"]

        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe

        process = task

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if let line = String(data: data, encoding: .utf8), !line.isEmpty {
                Task { @MainActor in
                    self?.appendOutput(Self.cleanTerminalOutput(line))
                }
            }
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                try task.run()
                task.waitUntilExit()

                pipe.fileHandleForReading.readabilityHandler = nil
                let remaining = pipe.fileHandleForReading.readDataToEndOfFile()
                if let line = String(data: remaining, encoding: .utf8), !line.isEmpty {
                    Task { @MainActor in
                        self?.appendOutput(Self.cleanTerminalOutput(line))
                    }
                }

                Task { @MainActor in
                    self?.parseOutput()
                    self?.process = nil
                    self?.stopProgressTimer()
                }
            } catch {
                Task { @MainActor in
                    self?.state = .failed(error.localizedDescription)
                    self?.process = nil
                    self?.stopProgressTimer()
                }
            }
        }
    }

    func reset() {
        process?.terminate()
        process = nil
        stopProgressTimer()
        state = .idle
        liveOutput = ""
        progress = 0
    }

    private func startProgressTimer() {
        progressTimer?.invalidate()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.advanceFallbackProgress()
            }
        }
    }

    private func stopProgressTimer() {
        progressTimer?.invalidate()
        progressTimer = nil
    }

    private func advanceFallbackProgress() {
        guard state.isRunning else { return }

        // speedtest-cli does not expose true numeric progress. When its terminal output is buffered
        // by the app launch environment, keep the ring moving with a conservative time-based estimate.
        // Real CLI phase/dot parsing in updateProgressFromOutput() still wins whenever output streams.
        let elapsed = Date().timeIntervalSince(startedAt)

        if elapsed > 45 {
            process?.terminate()
            stopProgressTimer()
            state = .failed("Speedtest timed out after 45 seconds.")
            return
        }

        let estimated = min(0.97, 0.02 + (elapsed / 18.0) * 0.95)
        progress = max(progress, estimated)
    }

    private func appendOutput(_ text: String) {
        liveOutput += text
        updateProgressFromOutput()

        // The script(1) wrapper can occasionally keep the process alive after speedtest-cli has
        // already printed final results. As soon as Upload is present, parse and finish the UI.
        if state.isRunning && liveOutput.lowercased().contains("upload:") {
            parseOutput()
            if state.isDone {
                process?.terminate()
                stopProgressTimer()
            }
        }
    }

    private func updateProgressFromOutput() {
        let output = liveOutput.lowercased()
        var nextProgress = 0.02

        if output.contains("retrieving speedtest.net configuration") { nextProgress = max(nextProgress, 0.08) }
        if output.contains("testing from") { nextProgress = max(nextProgress, 0.14) }
        if output.contains("retrieving speedtest.net server list") { nextProgress = max(nextProgress, 0.22) }
        if output.contains("selecting best server") { nextProgress = max(nextProgress, 0.32) }
        if output.contains("hosted by") { nextProgress = max(nextProgress, 0.40) }

        if let downloadRange = output.range(of: "testing download speed") {
            let downloadTail = output[downloadRange.lowerBound...]
            let dots = min(downloadTail.filter { $0 == "." }.count, 80)
            nextProgress = max(nextProgress, 0.42 + (Double(dots) / 80.0) * 0.28)
        }
        if output.contains("download:") { nextProgress = max(nextProgress, 0.72) }

        if let uploadRange = output.range(of: "testing upload speed") {
            let uploadTail = output[uploadRange.lowerBound...]
            let dots = min(uploadTail.filter { $0 == "." }.count, 80)
            nextProgress = max(nextProgress, 0.74 + (Double(dots) / 80.0) * 0.22)
        }
        if output.contains("upload:") { nextProgress = max(nextProgress, 0.99) }

        progress = min(max(progress, nextProgress), 0.99)
    }

    private static func cleanTerminalOutput(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{0004}", with: "")
            .replacingOccurrences(of: "\u{0008}", with: "")
    }

    private func parseOutput() {
        var ping: Double = 0
        var download: Double = 0
        var upload: Double = 0

        for line in liveOutput.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            // Parse "Ping: 12.301 ms" (--simple format)
            // or "Download: 227.17 Mbit/s"
            // or "Upload: 198.05 Mbit/s"
            if let colonIdx = trimmed.firstIndex(of: ":") {
                let label = trimmed[..<colonIdx].trimmingCharacters(in: .whitespaces).lowercased()
                let rest = trimmed[trimmed.index(after: colonIdx)...].trimmingCharacters(in: .whitespaces)
                let numStr = rest.components(separatedBy: .whitespaces).first ?? ""
                    .replacingOccurrences(of: ",", with: ".")
                if let val = Double(numStr) {
                    switch label {
                    case "ping": ping = val
                    case "download": download = val
                    case "upload": upload = val
                    default: break
                    }
                }
            }

            // Parse "Hosted by ... [227.17 km]: 12.079 ms" (default format ping)
            if line.contains("Hosted by") || line.contains("hosted by") {
                if let lastColon = line.lastIndex(of: ":") {
                    let after = line[line.index(after: lastColon)...]
                        .trimmingCharacters(in: .whitespaces)
                    let numStr = after.components(separatedBy: .whitespaces).first ?? ""
                        .replacingOccurrences(of: ",", with: ".")
                    if let val = Double(numStr), ping == 0 {
                        ping = val
                    }
                }
            }
        }

        if ping > 0 || download > 0 || upload > 0 {
            progress = 1
            state = .done(ping: ping, download: download, upload: upload)
        } else {
            stopProgressTimer()
            state = .failed("Could not parse speedtest output.\nMake sure speedtest-cli is installed.")
        }
    }
}

// MARK: - Speedtest View

struct SpeedtestView: View {
    @StateObject private var monitor = WiFiMonitor()
    @StateObject private var speedtest = SpeedtestMonitor()

    var body: some View {
        VStack(spacing: 0) {
            if monitor.info.active {
                ScrollView {
                    VStack(spacing: 20) {
                        // Status ring / icon
                        ZStack {
                            Circle()
                                .stroke(Color.radarBg2, lineWidth: 12)
                                .frame(width: 140, height: 140)

                            Circle()
                                .trim(from: 0, to: speedtest.progress)
                                .stroke(
                                    AngularGradient(
                                        gradient: Gradient(colors: [Color.radarDim, Color.radarBright, Color.signalExcellent, Color.radarBright]),
                                        center: .center,
                                        startAngle: .degrees(-90),
                                        endAngle: .degrees(270)
                                    ),
                                    style: StrokeStyle(lineWidth: 12, lineCap: .round)
                                )
                                .rotationEffect(.degrees(-90))
                                .frame(width: 140, height: 140)
                                .animation(.easeInOut(duration: 0.25), value: speedtest.progress)

                            VStack(spacing: 2) {
                                if case .done = speedtest.state {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 32))
                                        .foregroundStyle(Color.signalExcellent)
                                    Text("Complete")
                                        .font(.caption2)
                                        .foregroundStyle(Color.textSecondary)
                                } else if case .failed = speedtest.state {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 28))
                                        .foregroundStyle(Color.signalWeak)
                                    Text("Failed")
                                        .font(.caption2)
                                        .foregroundStyle(Color.textSecondary)
                                } else if speedtest.state.isRunning {
                                    Text("\(Int(speedtest.progress * 100))%")
                                        .font(.system(.title2, design: .monospaced))
                                        .fontWeight(.bold)
                                        .foregroundStyle(Color.radarBright)
                                    Text("Testing...")
                                        .font(.caption2)
                                        .foregroundStyle(Color.textSecondary)
                                } else {
                                    Image(systemName: "speedometer")
                                        .font(.system(size: 34))
                                        .foregroundStyle(Color.radarDim)
                                    Text("Ready")
                                        .font(.caption2)
                                        .foregroundStyle(Color.textSecondary)
                                }
                            }
                        }
                        .padding(.top, AppLayout.contentTop)

                        // Content area
                        VStack(spacing: 12) {
                            switch speedtest.state {
                            case .idle:
                                VStack(spacing: 10) {
                                    Text("Run a Ookla Speedtest using\nthe official speedtest-cli")
                                        .font(.subheadline)
                                        .foregroundStyle(Color.textSecondary)
                                        .multilineTextAlignment(.center)

                                    Button(action: { speedtest.start() }) {
                                        HStack(spacing: 8) {
                                            Image(systemName: "play.fill")
                                            Text("Start Speedtest")
                                                .fontWeight(.semibold)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(Color.signalExcellent)
                                    .controlSize(.large)
                                }

                            case .running:
                                VStack(spacing: 10) {
                                    Text("Running speedtest-cli...")
                                        .font(.subheadline)
                                        .foregroundStyle(Color.textSecondary)

                                    ScrollView(.vertical) {
                                        Text(speedtest.liveOutput.isEmpty ? "Waiting for speedtest-cli output..." : speedtest.liveOutput)
                                            .font(.system(.caption, design: .monospaced))
                                            .foregroundStyle(speedtest.liveOutput.isEmpty ? Color.textTertiary : Color.radarBright)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .textSelection(.enabled)
                                    }
                                    .frame(maxHeight: 200)
                                    .padding(10)
                                    .background(Color.radarBg)
                                    .cornerRadius(8)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.radarGrid, lineWidth: 0.5))
                                }

                            case .done(let ping, let download, let upload):
                                VStack(spacing: 10) {
                                    HStack(spacing: 8) {
                                        resultCard(label: "Ping", value: String(format: "%.1f", ping), unit: "ms", color: Color.accentBlue)
                                        resultCard(label: "Download", value: String(format: "%.1f", download), unit: "Mbps", color: Color.signalExcellent)
                                        resultCard(label: "Upload", value: String(format: "%.1f", upload), unit: "Mbps", color: Color.signalFair)
                                    }

                                    Button(action: { speedtest.reset() }) {
                                        HStack(spacing: 6) {
                                            Image(systemName: "arrow.counterclockwise")
                                            Text("Test Again")
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(Color.radarMid)
                                    .controlSize(.small)
                                }

                            case .failed(let error):
                                VStack(spacing: 10) {
                                    Text(error)
                                        .font(.subheadline)
                                        .foregroundStyle(Color.signalDead)
                                        .multilineTextAlignment(.center)

                                    Button(action: { speedtest.reset() }) {
                                        HStack(spacing: 6) {
                                            Image(systemName: "arrow.counterclockwise")
                                            Text("Retry")
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(Color.radarMid)
                                    .controlSize(.small)
                                }
                            }
                        }
                        .padding(.horizontal, AppLayout.contentGutter)

                        Spacer(minLength: 0)
                    }
                }
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "wifi.slash").font(.system(size: 44)).foregroundStyle(Color.signalDead)
                    Text("Wi-Fi Not Active").font(.title3).foregroundStyle(Color.textSecondary)
                }
                .padding(44)
            }

            Divider().background(Color.radarGrid)

            HStack {
                HStack(spacing: 4) {
                    Circle().fill(speedtest.state.isIdle ? Color.radarGrid : speedtest.state.isDone ? Color.signalExcellent : Color.radarBright).frame(width: 6, height: 6)
                    Text(statusText).font(.caption2).foregroundStyle(Color.textTertiary)
                }
                Spacer()
                if speedtest.state.isRunning {
                    Button("Cancel") { speedtest.reset() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(Color.signalDead)
                }
            }
            .padding(.horizontal, AppLayout.contentGutter)
            .padding(.vertical, AppLayout.footerVertical)
            .background(Color.radarBg2)
        }
        .background(Color.panelBg)
    }

    var statusText: String {
        switch speedtest.state {
        case .idle: return "Idle"
        case .running: return "Running via speedtest-cli..."
        case .done: return "Completed"
        case .failed: return "Failed"
        }
    }

    func resultCard(label: String, value: String, unit: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 8, design: .monospaced))
                .foregroundStyle(Color.textTertiary)
            Text(value)
                .font(.system(.title3, design: .monospaced))
                .fontWeight(.bold)
                .foregroundStyle(color)
            Text(unit)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(Color.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(10)
        .background(Color.radarBg2)
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.panelBorder, lineWidth: 1))
    }
}

// MARK: - Main Tabbed Content

struct ContentView: View {
    @State private var selectedTab = 0

    var body: some View {
        VStack(spacing: 0) {
            // Tab bar
            HStack(spacing: 0) {
                tabButton(index: 0, icon: "wifi", label: "Signal")
                tabButton(index: 1, icon: "antenna.radiowaves.left.and.right", label: "Radar")
                tabButton(index: 2, icon: "speedometer", label: "Speedtest")
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .background(Color.radarBg2)

            Divider().background(Color.radarGrid)

            // Content
            switch selectedTab {
            case 0: SignalView()
            case 1: RadarView()
            case 2: SpeedtestView()
            default: SignalView()
            }
        }
        .frame(width: 400)
        .background(Color.panelBg)
        .preferredColorScheme(.dark)
        .onAppear(perform: configureWindow)
    }

    func tabButton(index: Int, icon: String, label: String) -> some View {
        Button(action: { selectedTab = index }) {
            VStack(spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 12))
                    Text(label)
                        .font(.system(size: 13, weight: selectedTab == index ? .semibold : .regular))
                }
                .foregroundStyle(selectedTab == index ? Color.radarBright : Color.textTertiary)
                .padding(.vertical, 8)

                Rectangle()
                    .fill(selectedTab == index ? Color.radarBright : .clear)
                    .frame(height: 2)
                    .shadow(color: Color.radarBright.opacity(0.4), radius: 2)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    func configureWindow() {
        guard let window = NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first else { return }
        window.level = .floating
        window.styleMask.remove(.resizable)
        window.styleMask.insert(.titled)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.center()
        window.backgroundColor = NSColor.black
    }
}

// MARK: - App Entry

@main
struct WiFiSignalApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}
