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
                // Clean minimalist brushed outer ring
                Circle()
                    .stroke(Color.white.opacity(0.28), lineWidth: 2.5)
                    .frame(width: 72, height: 72)

                // Progress arc when mid-way through Half-Frame or Double Exposure
                if pendingStepBadge != nil {
                    Circle()
                        .trim(from: 0, to: 0.5)
                        .stroke(accentColor, style: StrokeStyle(lineWidth: 3.0, lineCap: .round))
                        .frame(width: 72, height: 72)
                        .rotationEffect(.degrees(-90))
                }

                // Pure machined ivory/matte shutter core
                Circle()
                    .fill(
                        isCountdownActive
                        ? Color(hex: 0xFF453A)
                        : Color(hex: 0xF4F3EF)
                    )
                    .frame(width: 58, height: 58)
                    .scaleEffect(isPressed ? 0.90 : 1.0)
                    .shadow(color: .black.opacity(0.45), radius: 6, y: 2)

                if isBusy {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(Color(hex: 0x151517))
                } else if isCountdownActive {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white)
                        .frame(width: 17, height: 17)
                } else if let badge = pendingStepBadge {
                    Text(badge)
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .foregroundColor(Color(hex: 0x151517))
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
