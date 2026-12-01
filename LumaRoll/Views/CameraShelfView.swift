import SwiftUI

struct CameraShelfView: View {
    @ObservedObject var cameraManager: CameraManager
    @ObservedObject var photoStore: PhotoStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedCategory: CameraCategory = .all
    @State private var showBodySettings = false

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var filteredCameras: [CameraProfile] {
        switch selectedCategory {
        case .all:
            return CameraProfile.allCameras
        case .favorites:
            let favs = CameraProfile.allCameras.filter { cameraManager.favoriteCameraIds.contains($0.id) }
            return favs.isEmpty ? CameraProfile.allCameras : favs
        default:
            return CameraProfile.allCameras.filter { $0.category == selectedCategory }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: 0x0A0A0C).ignoresSafeArea()

                VStack(spacing: 0) {
                    // Clean horizontal category tabs
                    categoryBar
                        .padding(.top, 6)
                        .padding(.bottom, 12)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            // Subtle active camera summary strip
                            activeCameraStrip

                            // 2-Column Clean Camera Collection Grid
                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(filteredCameras) { profile in
                                    cameraCard(for: profile)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 28)
                    }
                }
            }
            .navigationTitle("底片機型  (\(CameraProfile.allCameras.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color(hex: 0x0A0A0C), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        SoundHapticEngine.shared.playButtonTap()
                        showBodySettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(Color.white.opacity(0.8))
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(cameraManager.activeProfile.accentColor)
                }
            }
            .sheet(isPresented: $showBodySettings) {
                BodySettingsSheet(cameraManager: cameraManager, photoStore: photoStore)
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Category Tabs

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CameraCategory.allCases) { category in
                    let isSelected = (category == selectedCategory)
                    Button {
                        SoundHapticEngine.shared.playDialTick()
                        withAnimation(.easeInOut(duration: 0.16)) {
                            selectedCategory = category
                        }
                    } label: {
                        Text(category.rawValue)
                            .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                            .foregroundColor(isSelected ? .black : Color.white.opacity(0.65))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Color.white : Color(hex: 0x16161A))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Active Camera Compact Strip

    private var activeCameraStrip: some View {
        let profile = cameraManager.activeProfile
        return HStack(spacing: 12) {
            RetroCameraIllustration(profile: profile, compact: true)
                .frame(width: 64, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(profile.name)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                    Text(profile.filmFormat)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(profile.accentColor)
                }
                Text(profile.description)
                    .font(.system(size: 11.5))
                    .foregroundColor(Color.white.opacity(0.58))
                    .lineLimit(2)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(hex: 0x151519))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 0.8)
                )
        )
    }

    // MARK: - Minimal Camera Card

    private func cameraCard(for profile: CameraProfile) -> some View {
        let isSelected = (profile.id == cameraManager.activeProfile.id)
        let isFavorite = cameraManager.favoriteCameraIds.contains(profile.id)

        return ZStack(alignment: .topTrailing) {
            Button {
                SoundHapticEngine.shared.playDialTick()
                cameraManager.activeProfile = profile
                dismiss()
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    // Era tag
                    Text(profile.eraTag)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(isSelected ? .black : Color.white.opacity(0.58))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(isSelected ? profile.accentColor : Color.white.opacity(0.08))
                        .clipShape(Capsule())

                    // Camera illustration
                    HStack {
                        Spacer()
                        RetroCameraIllustration(profile: profile, compact: false)
                            .frame(height: 58)
                        Spacer()
                    }
                    .padding(.vertical, 2)

                    // Name, subtitle & 3-dot film palette preview
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(profile.code)
                                .font(.system(size: 13.5, weight: .heavy, design: .monospaced))
                                .foregroundColor(.white)
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            HStack(spacing: 3) {
                                ForEach(profile.swatchHexes, id: \.self) { hex in
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 7, height: 7)
                                        .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 0.5))
                                }
                            }
                        }

                        Text(profile.subtitle)
                            .font(.system(size: 11))
                            .foregroundColor(Color.white.opacity(0.54))
                            .lineLimit(1)
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(isSelected ? Color(hex: 0x1E1E24) : Color(hex: 0x141418))
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(
                                    isSelected ? profile.accentColor : Color.white.opacity(0.07),
                                    lineWidth: isSelected ? 1.4 : 0.8
                                )
                        )
                )
            }
            .buttonStyle(.plain)

            // Favorite Star toggle
            Button {
                cameraManager.toggleFavorite(cameraId: profile.id)
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(isFavorite ? Color(hex: 0xFFB84D) : Color.white.opacity(0.28))
                    .padding(10)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Clean Body & Darkroom Settings Sheet

private struct BodySettingsSheet: View {
    @ObservedObject var cameraManager: CameraManager
    @ObservedObject var photoStore: PhotoStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: 0x0A0A0C).ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        // Grain intensity selector
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("底片顆粒感")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                                Spacer()
                                Text(grainLabel)
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(cameraManager.activeProfile.accentColor)
                            }

                            HStack(spacing: 8) {
                                grainPill("無", value: 0.0)
                                grainPill("柔和", value: 0.6)
                                grainPill("標準", value: 1.0)
                                grainPill("濃郁", value: 1.45)
                            }
                        }
                        .padding(14)
                        .background(Color(hex: 0x151519))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        // Switches
                        VStack(spacing: 0) {
                            settingToggle("構圖九宮格", subtitle: "觀景窗顯示三分輔助線", isOn: $cameraManager.showGrid)
                            Divider().background(Color.white.opacity(0.07)).padding(.leading, 14)
                            settingToggle("機械快門與撥盤音效", subtitle: "隨手機靜音開關自動靜音", isOn: $cameraManager.soundEnabled)
                            Divider().background(Color.white.opacity(0.07)).padding(.leading, 14)
                            settingToggle("自動存入 iPhone 系統相簿", subtitle: "同時保留於 App 暗房底片捲", isOn: $photoStore.autoSaveToPhotos)
                        }
                        .background(Color(hex: 0x151519))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .padding(16)
                }
            }
            .navigationTitle("機身設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundColor(cameraManager.activeProfile.accentColor)
                }
            }
        }
        .presentationDetents([.medium])
        .preferredColorScheme(.dark)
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
                .foregroundColor(active ? .black : Color.white.opacity(0.72))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(active ? cameraManager.activeProfile.accentColor : Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func settingToggle(_ title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(Color.white.opacity(0.48))
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(cameraManager.activeProfile.accentColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
