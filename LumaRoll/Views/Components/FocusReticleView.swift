import SwiftUI

struct FocusReticleView: View {
    let position: CGPoint
    let accentColor: Color

    @State private var appeared = false

    var body: some View {
        ZStack {
            // Split-corner rangefinder focus brackets
            FocusBracketShape()
                .stroke(accentColor, lineWidth: 1.6)
                .frame(width: 66, height: 66)

            // Inner amber/accent crosshair ticks
            Rectangle()
                .fill(accentColor)
                .frame(width: 12, height: 1.3)
            Rectangle()
                .fill(accentColor)
                .frame(width: 1.3, height: 12)
        }
        .scaleEffect(appeared ? 1.0 : 1.24)
        .opacity(appeared ? 1.0 : 0.4)
        .shadow(color: .black.opacity(0.65), radius: 2)
        .position(position)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) {
                appeared = true
            }
        }
    }
}

private struct FocusBracketShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let len: CGFloat = 14
        let minX = rect.minX
        let maxX = rect.maxX
        let minY = rect.minY
        let maxY = rect.maxY

        // Top-left
        path.move(to: CGPoint(x: minX, y: minY + len))
        path.addLine(to: CGPoint(x: minX, y: minY))
        path.addLine(to: CGPoint(x: minX + len, y: minY))

        // Top-right
        path.move(to: CGPoint(x: maxX - len, y: minY))
        path.addLine(to: CGPoint(x: maxX, y: minY))
        path.addLine(to: CGPoint(x: maxX, y: minY + len))

        // Bottom-right
        path.move(to: CGPoint(x: maxX, y: maxY - len))
        path.addLine(to: CGPoint(x: maxX, y: maxY))
        path.addLine(to: CGPoint(x: maxX - len, y: maxY))

        // Bottom-left
        path.move(to: CGPoint(x: minX + len, y: maxY))
        path.addLine(to: CGPoint(x: minX, y: maxY))
        path.addLine(to: CGPoint(x: minX, y: maxY - len))

        return path
    }
}
