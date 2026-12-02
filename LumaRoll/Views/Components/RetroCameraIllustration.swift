import SwiftUI

struct RetroCameraIllustration: View {
    let profile: CameraProfile
    var compact: Bool = false

    var body: some View {
        ZStack {
            switch profile.bodyStyle {
            case .classicCompact:
                classicCompactBody
            case .silverRangefinder:
                silverRangefinderBody
            case .retroPlastic:
                retroPlasticBody
            case .y2kMetallicCCD:
                y2kCCDBody
            case .cinemaSLR:
                cinemaSLRBody
            case .instantBox:
                instantPolaroidBody
            case .instaxMiniBody:
                instaxMiniBodyView
            case .halfFrame35:
                halfFrameBody
            case .fisheyeLomo:
                fisheyeLomoBody
            case .matteStreetGR:
                matteStreetGRBody
            case .portraitSLR:
                portraitSLRBody
            }
        }
        .aspectRatio(1.42, contentMode: .fit)
    }

    // MARK: - CPM35 / GOLD 200 / DQS Classic Compact
    private var classicCompactBody: some View {
        ZStack {
            RoundedRectangle(cornerRadius: compact ? 8 : 13, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x353330), Color(hex: 0x1A1918), Color(hex: 0x101011)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 8 : 13, style: .continuous)
                        .stroke(Color.white.opacity(0.18), lineWidth: 1)
                )

            // Brushed leatherette grip strip on left
            HStack {
                RoundedRectangle(cornerRadius: compact ? 4 : 7)
                    .fill(Color.black.opacity(0.35))
                    .frame(width: compact ? 9 : 17)
                    .padding(.vertical, compact ? 4 : 8)
                    .padding(.leading, compact ? 4 : 7)
                Spacer()
            }

            // Signature accent stripe
            VStack {
                Spacer()
                Rectangle()
                    .fill(profile.accentColor.opacity(0.95))
                    .frame(height: compact ? 2.8 : 4.5)
                Spacer().frame(height: compact ? 7 : 13)
            }
            .clipShape(RoundedRectangle(cornerRadius: compact ? 8 : 13, style: .continuous))

            // Top flash window + optical viewfinder + self-timer LED
            HStack {
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.92), Color(hex: 0xD8D4CC)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: compact ? 11 : 19, height: compact ? 5 : 9)
                Spacer()
                Circle()
                    .fill(profile.accentColor)
                    .frame(width: compact ? 3.5 : 5.5, height: compact ? 3.5 : 5.5)
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(hex: 0x090A0C))
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.white.opacity(0.28), lineWidth: 0.7))
                    .frame(width: compact ? 8 : 13, height: compact ? 6 : 9)
            }
            .padding(.horizontal, compact ? 6 : 12)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, compact ? 5 : 9)

            lensBarrel(size: compact ? 22 : 41, ringColor: Color(hex: 0xC6C2BC), tintColor: profile.accentColor)
                .offset(x: compact ? 3 : 5, y: compact ? 3 : 5)
        }
    }

    // MARK: - CLASSIC U / GR F Silver Rangefinder
    private var silverRangefinderBody: some View {
        ZStack {
            RoundedRectangle(cornerRadius: compact ? 8 : 13, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x1D201F), Color(hex: 0x101211)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    VStack(spacing: 0) {
                        LinearGradient(
                            colors: [Color(hex: 0xEEF0EF), Color(hex: 0xB8BFBD), Color(hex: 0x9CA3A1)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: compact ? 13 : 25)
                        Spacer()
                    }
                    .clipShape(RoundedRectangle(cornerRadius: compact ? 8 : 13, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 8 : 13, style: .continuous)
                        .stroke(Color.white.opacity(0.26), lineWidth: 1)
                )

            HStack(spacing: compact ? 3 : 6) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(hex: 0x1B2B26))
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.white.opacity(0.35), lineWidth: 0.5))
                    .frame(width: compact ? 10 : 18, height: compact ? 6 : 10)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(profile.accentColor.opacity(0.95))
                    .frame(width: compact ? 4 : 7, height: compact ? 5 : 8)
                Spacer()
                Circle()
                    .fill(Color(hex: 0x333837))
                    .overlay(Circle().stroke(Color.white.opacity(0.3), lineWidth: 0.5))
                    .frame(width: compact ? 6 : 10, height: compact ? 6 : 10)
            }
            .padding(.horizontal, compact ? 6 : 12)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, compact ? 4 : 7)

            lensBarrel(size: compact ? 23 : 42, ringColor: Color(hex: 0xDCE1DF), tintColor: profile.accentColor)
                .offset(y: compact ? 4 : 8)
        }
    }

    // MARK: - D CLASSIC / 135 NEGA / FQS R Retro Point & Shoot
    private var retroPlasticBody: some View {
        ZStack {
            RoundedRectangle(cornerRadius: compact ? 8 : 13, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x3A3229), Color(hex: 0x1B1712)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 8 : 13, style: .continuous)
                        .stroke(profile.accentColor.opacity(0.45), lineWidth: 1)
                )

            HStack {
                RoundedRectangle(cornerRadius: compact ? 4 : 7)
                    .fill(Color.black.opacity(0.42))
                    .overlay(
                        RoundedRectangle(cornerRadius: compact ? 4 : 7)
                            .stroke(Color.white.opacity(0.08), lineWidth: 0.6)
                    )
                    .frame(width: compact ? 10 : 20)
                    .padding(.vertical, compact ? 4 : 7)
                    .padding(.leading, compact ? 4 : 7)
                Spacer()
            }

            HStack {
                Spacer()
                RoundedRectangle(cornerRadius: 3)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xFFF2D1), profile.accentColor],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: compact ? 14 : 24, height: compact ? 5 : 9)
            }
            .padding(.horizontal, compact ? 6 : 12)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, compact ? 5 : 9)

            lensBarrel(size: compact ? 21 : 39, ringColor: profile.accentColor.opacity(0.9), tintColor: profile.accentColor)
                .offset(x: compact ? 3 : 6, y: compact ? 3 : 5)
        }
    }

    // MARK: - CCD R / D FUNS / S 67 Metallic Digital
    private var y2kCCDBody: some View {
        ZStack {
            RoundedRectangle(cornerRadius: compact ? 9 : 15, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xECEFF5), Color(hex: 0x9CA7BA), Color(hex: 0xC6CFDE)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 9 : 15, style: .continuous)
                        .stroke(Color.white.opacity(0.75), lineWidth: 1)
                )

            HStack {
                Capsule()
                    .fill(Color.white.opacity(0.96))
                    .overlay(Capsule().stroke(profile.accentColor, lineWidth: 1))
                    .frame(width: compact ? 12 : 22, height: compact ? 5 : 9)
                Spacer()
                Circle()
                    .fill(profile.accentColor)
                    .frame(width: compact ? 5 : 8, height: compact ? 5 : 8)
            }
            .padding(.horizontal, compact ? 6 : 12)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, compact ? 5 : 9)

            lensBarrel(size: compact ? 23 : 42, ringColor: Color.white, tintColor: profile.accentColor)
                .offset(x: compact ? 4 : 8, y: compact ? 3 : 5)
        }
    }

    // MARK: - FXN 800T / NTC 16 / KINO 239 Cinema SLR
    private var cinemaSLRBody: some View {
        ZStack {
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: compact ? 4 : 6)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x2F323A), Color(hex: 0x1D1F24)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: compact ? 18 : 34, height: compact ? 6 : 10)
                    .offset(y: compact ? 2 : 3)

                RoundedRectangle(cornerRadius: compact ? 7 : 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x24272F), Color(hex: 0x0F1115)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: compact ? 7 : 12, style: .continuous)
                            .stroke(Color.white.opacity(0.18), lineWidth: 1)
                    )
            }

            lensBarrel(size: compact ? 24 : 44, ringColor: profile.accentColor, tintColor: Color(hex: 0x5EC8FF))
                .offset(y: compact ? 3 : 5)
        }
    }

    // MARK: - PORTRA 400 / EKTAR 100 / SLIDE 64 Classic Chrome SLR
    private var portraitSLRBody: some View {
        ZStack {
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: compact ? 4 : 6)
                    .fill(Color(hex: 0xE2DFD7))
                    .frame(width: compact ? 18 : 34, height: compact ? 6 : 10)
                    .offset(y: compact ? 2 : 3)

                RoundedRectangle(cornerRadius: compact ? 7 : 12, style: .continuous)
                    .fill(Color(hex: 0x231F1D))
                    .overlay(
                        VStack(spacing: 0) {
                            LinearGradient(
                                colors: [Color(hex: 0xE6E2DA), Color(hex: 0xC6C1B8)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: compact ? 8 : 14)
                            Spacer()
                        }
                        .clipShape(RoundedRectangle(cornerRadius: compact ? 7 : 12, style: .continuous))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: compact ? 7 : 12, style: .continuous)
                            .stroke(Color.white.opacity(0.25), lineWidth: 1)
                    )
            }

            lensBarrel(size: compact ? 24 : 43, ringColor: Color(hex: 0xECE8E0), tintColor: profile.accentColor)
                .offset(y: compact ? 4 : 6)
        }
    }

    // MARK: - INST C Vintage Instant Polaroid Box
    private var instantPolaroidBody: some View {
        ZStack {
            RoundedRectangle(cornerRadius: compact ? 9 : 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xF7F3EA), Color(hex: 0xDDD4C4)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 9 : 14, style: .continuous)
                        .stroke(Color.white.opacity(0.8), lineWidth: 1)
                )

            HStack(spacing: 0) {
                Color(hex: 0xE84B3C)
                Color(hex: 0xF59D2A)
                Color(hex: 0xF3CA40)
                Color(hex: 0x45B26B)
                Color(hex: 0x3B8AE8)
            }
            .frame(width: compact ? 8 : 14)
            .clipShape(RoundedRectangle(cornerRadius: compact ? 9 : 14, style: .continuous))

            HStack {
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(Color(hex: 0x242220))
                    .frame(width: compact ? 9 : 16, height: compact ? 6 : 10)
                Spacer()
                Circle()
                    .fill(Color(hex: 0xE64B3C))
                    .frame(width: compact ? 6 : 10, height: compact ? 6 : 10)
            }
            .padding(.horizontal, compact ? 6 : 12)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, compact ? 5 : 9)

            lensBarrel(size: compact ? 21 : 38, ringColor: Color(hex: 0x2B2927), tintColor: profile.accentColor)
                .offset(y: compact ? 2 : 4)
        }
    }

    // MARK: - MINI 90 Instax Mini Body
    private var instaxMiniBodyView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: compact ? 10 : 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xEFF7F8), Color(hex: 0xC6DFE4)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 10 : 16, style: .continuous)
                        .stroke(Color.white.opacity(0.85), lineWidth: 1)
                )

            HStack {
                Circle()
                    .fill(profile.accentColor)
                    .frame(width: compact ? 7 : 12, height: compact ? 7 : 12)
                Spacer()
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.black.opacity(0.15), lineWidth: 0.7))
                    .frame(width: compact ? 10 : 18, height: compact ? 5 : 9)
            }
            .padding(.horizontal, compact ? 6 : 12)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, compact ? 5 : 9)

            lensBarrel(size: compact ? 22 : 40, ringColor: Color.white, tintColor: profile.accentColor)
                .offset(x: compact ? 2 : 4, y: compact ? 2 : 4)
        }
    }

    // MARK: - HALF 35 Half-Frame 35mm
    private var halfFrameBody: some View {
        ZStack {
            RoundedRectangle(cornerRadius: compact ? 8 : 13, style: .continuous)
                .fill(Color(hex: 0x1E1C1A))
                .overlay(
                    VStack(spacing: 0) {
                        Color(hex: 0xD8D2C6).frame(height: compact ? 10 : 19)
                        Spacer()
                    }
                    .clipShape(RoundedRectangle(cornerRadius: compact ? 8 : 13, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 8 : 13, style: .continuous)
                        .stroke(profile.accentColor.opacity(0.5), lineWidth: 1)
                )

            HStack(spacing: compact ? 2 : 3) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(profile.accentColor)
                    .frame(width: compact ? 4 : 7, height: compact ? 6 : 10)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(profile.accentColor.opacity(0.45))
                    .frame(width: compact ? 4 : 7, height: compact ? 6 : 10)
                Spacer()
            }
            .padding(.horizontal, compact ? 6 : 12)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, compact ? 4 : 6)

            lensBarrel(size: compact ? 22 : 40, ringColor: Color(hex: 0xCFC9BE), tintColor: profile.accentColor)
                .offset(x: compact ? 3 : 6, y: compact ? 3 : 6)
        }
    }

    // MARK: - FISHEYE Lomo Bulbous Wide Lens
    private var fisheyeLomoBody: some View {
        ZStack {
            RoundedRectangle(cornerRadius: compact ? 9 : 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x2E261E), Color(hex: 0x16120E)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 9 : 14, style: .continuous)
                        .stroke(profile.accentColor.opacity(0.7), lineWidth: 1.2)
                )

            lensBarrel(size: compact ? 29 : 52, ringColor: profile.accentColor, tintColor: Color(hex: 0x3EC7A6))
                .offset(y: compact ? 1 : 2)
        }
    }

    // MARK: - GR MONO / HP5 / GR POS Matte Street Camera
    private var matteStreetGRBody: some View {
        ZStack {
            RoundedRectangle(cornerRadius: compact ? 6 : 10, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x28282C), Color(hex: 0x111113)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 6 : 10, style: .continuous)
                        .stroke(Color.white.opacity(0.22), lineWidth: 1)
                )

            HStack {
                Text("GR")
                    .font(.system(size: compact ? 7 : 11, weight: .black, design: .monospaced))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()
                Circle()
                    .fill(profile.accentColor)
                    .frame(width: compact ? 4 : 6, height: compact ? 4 : 6)
            }
            .padding(.horizontal, compact ? 6 : 12)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, compact ? 5 : 9)

            lensBarrel(size: compact ? 23 : 42, ringColor: profile.accentColor.opacity(0.9), tintColor: profile.accentColor)
                .offset(x: compact ? 3 : 5, y: compact ? 3 : 5)
        }
    }

    // MARK: - Multi-Coated Optical Lens Barrel
    private func lensBarrel(size: CGFloat, ringColor: Color, tintColor: Color) -> some View {
        ZStack {
            Circle()
                .fill(Color(hex: 0x0A0B0D))
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.65), radius: compact ? 2 : 5, y: compact ? 1 : 2.5)

            Circle()
                .stroke(ringColor.opacity(0.92), lineWidth: compact ? 1.5 : 2.4)
                .frame(width: size - (compact ? 2 : 4), height: size - (compact ? 2 : 4))

            Circle()
                .stroke(Color.white.opacity(0.18), lineWidth: 0.7)
                .frame(width: size * 0.78, height: size * 0.78)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            tintColor.opacity(0.55),
                            Color(hex: 0x121923),
                            Color.black
                        ],
                        center: .topLeading,
                        startRadius: 1,
                        endRadius: size * 0.44
                    )
                )
                .frame(width: size * 0.64, height: size * 0.64)

            Circle()
                .fill(Color.white.opacity(0.86))
                .frame(width: size * 0.16, height: size * 0.16)
                .offset(x: -size * 0.14, y: -size * 0.14)

            Circle()
                .fill(tintColor.opacity(0.65))
                .frame(width: size * 0.08, height: size * 0.08)
                .offset(x: size * 0.12, y: size * 0.12)
        }
    }
}
