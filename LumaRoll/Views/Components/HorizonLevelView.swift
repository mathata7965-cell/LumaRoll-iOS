import SwiftUI
import CoreMotion

/// Dazz Cam style optical crosshair horizon level indicator using CoreMotion gravity
struct HorizonLevelView: View {
    let accentColor: Color

    @State private var rollAngleRadians: Double = 0.0
    @State private var motionManager = CMMotionManager()

    private var isLevel: Bool {
        abs(rollAngleRadians * 180.0 / .pi) < 1.6
    }

    var body: some View {
        ZStack {
            // Fixed center reference ticks
            HStack(spacing: 52) {
                Rectangle()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 10, height: 1)
                Rectangle()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 10, height: 1)
            }

            // Live horizon balance bar
            HStack(spacing: 0) {
                Rectangle()
                    .fill(isLevel ? accentColor : Color.white.opacity(0.75))
                    .frame(width: 24, height: isLevel ? 1.8 : 1.1)

                Circle()
                    .stroke(isLevel ? accentColor : Color.white.opacity(0.75), lineWidth: isLevel ? 1.5 : 1.0)
                    .frame(width: 8, height: 8)
                    .padding(.horizontal, 4)

                Rectangle()
                    .fill(isLevel ? accentColor : Color.white.opacity(0.75))
                    .frame(width: 24, height: isLevel ? 1.8 : 1.1)
            }
            .rotationEffect(.radians(rollAngleRadians))
            .shadow(color: .black.opacity(0.65), radius: 2)
        }
        .allowsHitTesting(false)
        .onAppear {
            startMotion()
        }
        .onDisappear {
            motionManager.stopAccelerometerUpdates()
        }
    }

    private func startMotion() {
        guard motionManager.isAccelerometerAvailable else { return }
        motionManager.accelerometerUpdateInterval = 1.0 / 30.0
        motionManager.startAccelerometerUpdates(to: .main) { data, _ in
            guard let g = data?.acceleration else { return }
            let angle = atan2(g.x, -g.y)
            withAnimation(.linear(duration: 0.06)) {
                self.rollAngleRadians = -angle
            }
        }
    }
}
