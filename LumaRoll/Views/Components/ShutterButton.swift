import SwiftUI

struct ShutterButton: View {
    let accentColor: Color
    var bodyStyle: CameraBodyStyle = .classicCompact
    let isBusy: Bool
    let isCountdownActive: Bool
    let pendingStepBadge: String?
    let action: () -> Void

    @State private var isPressed = false

    private var coreGradient: LinearGradient {
        if isCountdownActive {
            return LinearGradient(
                colors: [Color(hex: 0xFF5A4E), Color(hex: 0xD92B20)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        switch bodyStyle {
        case .instantBox:
            return LinearGradient(
                colors: [Color(hex: 0xF54C3E), Color(hex: 0xC92A1D)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .y2kMetallicCCD:
            return LinearGradient(
                colors: [Color(hex: 0xF5F7FA), Color(hex: 0xBAC3D0)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        default:
            return LinearGradient(
                colors: [Color(hex: 0xF8F6F0), Color(hex: 0xDAD5CA)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                // Machined recessed outer housing
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x26282E), Color(hex: 0x0C0D10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 78, height: 78)
                    .shadow(color: .black.opacity(0.65), radius: 6, y: 3)

                // Knurled metallic collar ticks
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                    let rOuter: CGFloat = 37.5
                    let rInner: CGFloat = 33.0
                    let count = 44
                    for i in 0..<count {
                        let angle = CGFloat(i) / CGFloat(count) * .pi * 2.0
                        var p = Path()
                        p.move(to: CGPoint(x: center.x + cos(angle) * rInner, y: center.y + sin(angle) * rInner))
                        p.addLine(to: CGPoint(x: center.x + cos(angle) * rOuter, y: center.y + sin(angle) * rOuter))
                        ctx.stroke(p, with: .color(Color.white.opacity(i % 2 == 0 ? 0.24 : 0.10)), lineWidth: 1.0)
                    }
                }
                .frame(width: 78, height: 78)

                // Accent collar ring
                Circle()
                    .stroke(accentColor.opacity(0.55), lineWidth: 1.2)
                    .frame(width: 65, height: 65)

                // Progress arc when mid-way through Half-Frame or Double Exposure
                if pendingStepBadge != nil {
                    Circle()
                        .trim(from: 0, to: 0.5)
                        .stroke(accentColor, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                        .frame(width: 74, height: 74)
                        .rotationEffect(.degrees(-90))
                }

                // Concave machined shutter cap
                Circle()
                    .fill(coreGradient)
                    .frame(width: 57, height: 57)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.55), lineWidth: 0.8)
                    )
                    .overlay(
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [Color.black.opacity(0.08), Color.clear],
                                    center: .center,
                                    startRadius: 2,
                                    endRadius: 28
                                )
                            )
                    )
                    .scaleEffect(isPressed ? 0.90 : 1.0)
                    .shadow(color: .black.opacity(0.5), radius: 4, y: 2)

                if isBusy {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(bodyStyle == .instantBox ? .white : Color(hex: 0x151517))
                } else if isCountdownActive {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white)
                        .frame(width: 17, height: 17)
                } else if let badge = pendingStepBadge {
                    Text(badge)
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .foregroundColor(bodyStyle == .instantBox ? .white : Color(hex: 0x151517))
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        withAnimation(.easeOut(duration: 0.08)) { isPressed = true }
                    }
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.62)) { isPressed = false }
                }
        )
    }
}
