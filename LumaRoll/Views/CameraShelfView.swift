import SwiftUI

struct CameraShelfView: View {
    @ObservedObject var cameraManager: CameraManager
    @ObservedObject var photoStore: PhotoStore
    @Environment(\.dismiss) private var dismiss

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: 0x0E0E10).ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        // Active Camera Spec Banner
                        activeCameraHeader

                        // 8 Cameras Tactile Grid
                        VStack(alignment: .leading, spacing: 10) {
                            sectionLabel("CLASSIC CAMERAS  •  8 款經典機型")

                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(CameraProfile.allCameras) { profile in
                                    cameraCard(for: profile)
                                }
                            }
                        }

                        // Darkroom & Camera Body Settings
                        VStack(alignment: .leading, spacing: 10) {
                            sectionLabel("DARKROOM & BODY  •  暗房設定")

                            VStack(spacing: 0) {
                                grainRow
                                dividerLine
                                toggleRow(
                                    title: "構圖九宮格",
                                    subtitle: "觀景窗顯示經典三分線輔助",
                                    icon: "grid",
                                    isOn: $cameraManager.showGrid
                                )
                                dividerLine
                                toggleRow(
                                    title: "機械快門與撥盤音效",
                                    subtitle: "依手機靜音開關自動靜音",
                                    icon: "speaker.wave.2.fill",
                                    isOn: $cameraManager.soundEnabled
                                )
                                dividerLine
                                toggleRow(
                                    title: "拍完自動存入系統相簿",
                                    subtitle: "同步保留於 App 暗房底片捲中",
                                    icon: "square.and.arrow.down.on.square.fill",
                                    isOn: $photoStore.autoSaveToPhotos
                                )
                            }
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color(hex: 0x18181C))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                    )
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle("底片機型庫")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color(hex: 0x0E0E10), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(cameraManager.activeProfile.accentColor)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var activeCameraHeader: some View {
        let profile = cameraManager.activeProfile
        return HStack(spacing: 14) {
            RetroCameraIllustration(profile: profile, compact: false)
                .frame(width: 96, height: 68)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(profile.name)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(.white)

                    Text(profile.isoLabel)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(profile.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(profile.accentColor.opacity(0.16))
                        .clipShape(Capsule())
                }

                Text(profile.description)
                    .font(.system(size: 12))
                    .foregroundColor(Color.white.opacity(0.72))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(hex: 0x1A1A1F))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(profile.accentColor.opacity(0.42), lineWidth: 1)
                )
        )
    }

    private func cameraCard(for profile: CameraProfile) -> some View {
        let isSelected = (profile.id == cameraManager.activeProfile.id)
        return Button {
            SoundHapticEngine.shared.playDialTick()
            cameraManager.activeProfile = profile
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(profile.eraTag)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(isSelected ? .black : Color.white.opacity(0.7))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(isSelected ? profile.accentColor : Color.white.opacity(0.08))
                        .clipShape(Capsule())

                    Spacer()

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundColor(profile.accentColor)
                    }
                }

                HStack {
                    Spacer()
                    RetroCameraIllustration(profile: profile, compact: false)
                        .frame(height: 62)
                    Spacer()
                }
                .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.code)
                        .font(.system(size: 14, weight: .heavy, design: .monospaced))
                        .foregroundColor(.white)

                    Text(profile.subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Color.white.opacity(0.62))
                        .lineLimit(1)
                }

                Text(profile.filmFormat)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(profile.accentColor.opacity(0.95))
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? Color(hex: 0x222229) : Color(hex: 0x16161A))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(
                                isSelected ? profile.accentColor : Color.white.opacity(0.08),
                                lineWidth: isSelected ? 1.6 : 1
                            )
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var grainRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "sparkles")
                    .foregroundColor(cameraManager.activeProfile.accentColor)
                    .frame(width: 24)
                Text("底片顆粒感強度")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                Spacer()
                Text(grainLabel)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(cameraManager.activeProfile.accentColor)
            }

            HStack(spacing: 8) {
                grainPill("無", value: 0.0)
                grainPill("柔和", value: 0.6)
                grainPill("標準", value: 1.0)
                grainPill("濃郁", value: 1.45)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var grainLabel: String {
        if cameraManager.grainMultiplier < 0.1 { return "OFF" }
        if cameraManager.grainMultiplier < 0.8 { return "SOFT" }
        if cameraManager.grainMultiplier < 1.2 { return "STD" }
        return "HEAVY"
    }

    private func grainPill(_ title: String, value: CGFloat) -> some View {
        let active = abs(cameraManager.grainMultiplier - value) < 0.15
        return Button {
            SoundHapticEngine.shared.playDialTick()
            cameraManager.grainMultiplier = value
        } label: {
            Text(title)
                .font(.system(size: 12, weight: active ? .bold : .medium))
                .foregroundColor(active ? .black : Color.white.opacity(0.75))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(active ? cameraManager.activeProfile.accentColor : Color.white.opacity(0.07))
                )
        }
        .buttonStyle(.plain)
    }

    private func toggleRow(title: String, subtitle: String, icon: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundColor(cameraManager.activeProfile.accentColor)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(Color.white.opacity(0.5))
            }

            Spacer()

            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(cameraManager.activeProfile.accentColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var dividerLine: some View {
        Divider()
            .background(Color.white.opacity(0.08))
            .padding(.leading, 50)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundColor(Color.white.opacity(0.5))
            .padding(.leading, 4)
    }
}
