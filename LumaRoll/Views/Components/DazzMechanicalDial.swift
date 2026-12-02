import SwiftUI

enum DazzDialMode: String, CaseIterable {
    case ev = "EV"
    case wb = "WB"
}

/// Dazz Cam signature knurled horizontal mechanical thumbwheel for Exposure (EV) & White Balance (WB)
struct DazzMechanicalDial: View {
    @Binding var exposureBias: Float
    @Binding var whiteBalanceShift: Float
    let accentColor: Color
    var onEVChanged: (Float) -> Void
    var onWBChanged: (Float) -> Void

    @State private var mode: DazzDialMode = .ev
    @State private var dragStartValue: Float? = nil
    @State private var lastTickStep: Int = 0

    private var currentValue: Float {
        mode == .ev ? exposureBias : whiteBalanceShift
    }

    private var valueRange: ClosedRange<Float> {
        mode == .ev ? (-2.0 ... 2.0) : (-1.0 ... 1.0)
    }

    private var readoutText: String {
        if mode == .ev {
            if abs(exposureBias) < 0.05 { return "AUTO" }
            return String(format: "%+.1f", exposureBias)
        } else {
            if abs(whiteBalanceShift) < 0.04 { return "AUTO" }
            let kelvin = Int(round(6500.0 + Double(whiteBalanceShift) * 2400.0))
            return "\(kelvin)K"
        }
    }

    private var isModified: Bool {
        abs(currentValue) >= 0.05
    }

    var body: some View {
        HStack(spacing: 8) {
            // Mode Switcher Pill (EV / WB)
            Button {
                SoundHapticEngine.shared.playDialTick()
                withAnimation(.easeInOut(duration: 0.14)) {
                    mode = (mode == .ev) ? .wb : .ev
                }
            } label: {
                HStack(spacing: 4) {
                    Circle()
                        .fill(isModified ? accentColor : Color.white.opacity(0.28))
                        .frame(width: 4.5, height: 4.5)
                    Text(mode.rawValue)
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundColor(.white.opacity(0.9))
                }
                .frame(width: 46, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(hex: 0x1A1B1F))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color.white.opacity(0.12), lineWidth: 0.7)
                        )
                )
            }
            .buttonStyle(.plain)

            // Recessed Knurled Thumbwheel Track
            GeometryReader { geo in
                let width = geo.size.width
                let height = geo.size.height
                let normalizedOffset = CGFloat(currentValue / (mode == .ev ? 2.0 : 1.0))

                ZStack {
                    // Recessed gunmetal channel
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0x09090B), Color(hex: 0x15161A), Color(hex: 0x0A0A0C)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                        )

                    // Sliding machined knurl ticks + scale marks
                    Canvas { ctx, size in
                        let spacing: CGFloat = 7.5
                        let travel = size.width * 0.36
                        let shiftX = -normalizedOffset * travel
                        let centerX = size.width * 0.5 + shiftX

                        let totalTicks = 28
                        for i in -totalTicks...totalTicks {
                            let x = centerX + CGFloat(i) * spacing
                            guard x > 4 && x < size.width - 4 else { continue }
                            let isMajor = (i % 5 == 0)
                            let isZero = (i == 0)
                            let distFromEdge = min(x, size.width - x) / (size.width * 0.5)
                            let fade = max(0.15, min(1.0, distFromEdge * 1.6))

                            let tickH: CGFloat = isZero ? 14 : (isMajor ? 11 : 7)
                            let y0 = (size.height - tickH) * 0.5
                            var path = Path()
                            path.move(to: CGPoint(x: x, y: y0))
                            path.addLine(to: CGPoint(x: x, y: y0 + tickH))

                            let color: Color = isZero
                                ? accentColor.opacity(0.9 * fade)
                                : (isMajor ? Color.white.opacity(0.45 * fade) : Color.white.opacity(0.18 * fade))
                            ctx.stroke(path, with: .color(color), lineWidth: isZero ? 1.6 : 1.0)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                    // Fixed center hairline indicator needle
                    Rectangle()
                        .fill(Color(hex: 0xFF7B29))
                        .frame(width: 2, height: height - 4)
                        .shadow(color: Color(hex: 0xFF6A1A).opacity(0.8), radius: 3)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            if dragStartValue == nil {
                                dragStartValue = currentValue
                                lastTickStep = Int(round(currentValue * 10))
                            }
                            let start = dragStartValue ?? currentValue
                            let span = mode == .ev ? Float(4.0) : Float(2.0)
                            let delta = Float(value.translation.width / max(120, width)) * span
                            let raw = start + delta
                            let stepped = round(raw * 10.0) / 10.0
                            let clamped = max(valueRange.lowerBound, min(valueRange.upperBound, stepped))

                            let newTickStep = Int(round(clamped * 10))
                            if newTickStep != lastTickStep {
                                lastTickStep = newTickStep
                                SoundHapticEngine.shared.playDialTick()
                            }

                            if mode == .ev {
                                onEVChanged(clamped)
                            } else {
                                onWBChanged(clamped)
                            }
                        }
                        .onEnded { _ in
                            dragStartValue = nil
                        }
                )
            }
            .frame(height: 28)

            // Readout Badge (tap to reset to AUTO)
            Button {
                SoundHapticEngine.shared.playButtonTap()
                if mode == .ev {
                    onEVChanged(0.0)
                } else {
                    onWBChanged(0.0)
                }
            } label: {
                Text(readoutText)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(isModified ? Color(hex: 0xFF8C3B) : Color.white.opacity(0.55))
                    .frame(width: 50, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: 0x101114))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(isModified ? Color(hex: 0xFF8C3B).opacity(0.45) : Color.white.opacity(0.1), lineWidth: 0.7)
                            )
                    )
            }
            .buttonStyle(.plain)
        }
    }
}
