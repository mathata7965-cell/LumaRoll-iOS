import SwiftUI

/// Authentic matte pebbled camera-back leatherette + brushed anodized metal chassis
struct DazzChassisBackground: View {
    var body: some View {
        ZStack {
            // Deep obsidian anodized chassis base
            LinearGradient(
                colors: [
                    Color(hex: 0x121316),
                    Color(hex: 0x0A0A0C),
                    Color(hex: 0x0D0D10)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Subtle pebbled vulcanite leatherette micro-grain
            Canvas { context, size in
                var rng: UInt64 = 0xDA22_CA3E_1994
                func nextVal() -> CGFloat {
                    rng = rng &* 6364136223846793005 &+ 1442695040888963407
                    return CGFloat((rng >> 33) & 0xFFFF_FFFF) / CGFloat(0xFFFF_FFFF)
                }

                let step: CGFloat = 6.0
                var y: CGFloat = 0
                while y < size.height {
                    var x: CGFloat = 0
                    while x < size.width {
                        let v = nextVal()
                        if v > 0.56 {
                            let r: CGFloat = v > 0.88 ? 1.5 : 1.0
                            let alpha = (v - 0.56) * 0.085
                            let rect = CGRect(x: x + nextVal() * 2.0, y: y + nextVal() * 2.0, width: r, height: r)
                            context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(alpha)))
                        }
                        x += step
                    }
                    y += step
                }
            }
            .allowsHitTesting(false)

            // Subtle top & bottom brushed anodized sheen
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Color.white.opacity(0.055), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 92)

                Spacer()

                LinearGradient(
                    colors: [Color.clear, Color.white.opacity(0.035)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 150)
            }
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }
}
