import SwiftUI

struct FocusReticleView: View {
    let position: CGPoint
    let accentColor: Color

    var body: some View {
        ZStack {
            // Outer split-corner retro optical focus box
            RoundedRectangle(cornerRadius: 3)
                .stroke(accentColor, lineWidth: 1.5)
                .frame(width: 68, height: 68)

            // Center crosshair ticks
            Rectangle()
                .fill(accentColor)
                .frame(width: 12, height: 1.2)
            Rectangle()
                .fill(accentColor)
                .frame(width: 1.2, height: 12)
        }
        .shadow(color: .black.opacity(0.6), radius: 2)
        .position(position)
        .allowsHitTesting(false)
    }
}
