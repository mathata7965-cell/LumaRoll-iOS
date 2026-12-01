import SwiftUI

struct ShutterButton: View {
    let accentColor: Color
    let isBusy: Bool
    let isCountdownActive: Bool
    let pendingStepBadge: String?
    let action: () -> Void

    @State private var isPressed = false

    var body: some View {
        Button(action: action) {
            ZStack {
                // Outer knurled metallic bezel
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x3D3E44), Color(hex: 0x191A1D)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 78, height: 78)
                    .overlay(
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.45), Color.white.opacity(0.08)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1.5
                            )
                    )
                    .shadow(color: .black.opacity(0.6), radius: 10, y: 4)

                // Dark recessed channel
                Circle()
                    .fill(Color(hex: 0x0B0B0D))
                    .frame(width: 66, height: 66)

                // Active ring accent when waiting for 2nd frame (Half-Frame or Double Exposure)
                if pendingStepBadge != nil {
                    Circle()
                        .trim(from: 0, to: 0.5)
                        .stroke(accentColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .frame(width: 72, height: 72)
                        .rotationEffect(.degrees(-90))
                }

                // Inner tactile machined shutter cap
                Circle()
                    .fill(
                        isCountdownActive
                        ? LinearGradient(colors: [Color(hex: 0xFF453A), Color(hex: 0xB8251E)], startPoint: .top, endPoint: .bottom)
                        : LinearGradient(colors: [Color(hex: 0xF3F2EE), Color(hex: 0xC9C6BE)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .frame(width: 56, height: 56)
                    .scaleEffect(isPressed ? 0.90 : 1.0)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.65), lineWidth: 1)
                            .scaleEffect(isPressed ? 0.90 : 1.0)
                    )

                if isBusy {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(Color(hex: 0x18181A))
                } else if isCountdownActive {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white)
                        .frame(width: 18, height: 18)
                } else if let badge = pendingStepBadge {
                    Text(badge)
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .foregroundColor(Color(hex: 0x18181A))
                } else {
                    // Subtle signature center indicator dot
                    Circle()
                        .fill(accentColor)
                        .frame(width: 10, height: 10)
                        .scaleEffect(isPressed ? 0.85 : 1.0)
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
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { isPressed = false }
                }
        )
    }
}
