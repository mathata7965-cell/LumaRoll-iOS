import SwiftUI

private enum AccessoryRackTab: String, CaseIterable {
    case lens = "鏡頭配件"
    case gel = "閃燈色片"
    case fx = "底片特效"
}

struct CameraShelfView: View {
    @ObservedObject var cameraManager: CameraManager
    @ObservedObject var photoStore: PhotoStore
    var initialFocus: ShelfInitialFocus = .cameras
    @Environment(\.dismiss) private var dismiss

    @State private var selectedCategory: CameraCategory = .all
    @State private var rackTab: AccessoryRackTab = .lens
    @State private var isRackExpanded: Bool = true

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
                Color(hex: 0x09090B).ignoresSafeArea()

                VStack(spacing: 0) {
                    // Dazz Physical Accessories Rack (Lens / Color Gel / Light Leak & Dust & Frame)
                    accessoriesRack
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                        .padding(.bottom, 10)

                    // Category Filter Tabs
                    categoryBar
                        .padding(.bottom, 10)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            activeCameraStrip

                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(filteredCameras) { profile in
                                    cameraCard(for: profile)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 28)
                    }
                }
            }
            .navigationTitle("相機與光學配件 (\(CameraProfile.allCameras.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color(hex: 0x09090B), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if cameraManager.activeAccessoryCount > 0 {
                        Button("重設配件") {
                            cameraManager.resetAccessories()
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.75))
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(cameraManager.activeProfile.accentColor)
                }
            }
            .onAppear {
                isRackExpanded = (initialFocus == .accessories) || (cameraManager.activeAccessoryCount > 0)
            }
        }
        .presentationDetents([.fraction(0.84), .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    // MARK: - Dazz Physical Accessories Rack

    private var accessoriesRack: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach(AccessoryRackTab.allCases, id: \.self) { tab in
                    let isSelected = (tab == rackTab) && isRackExpanded
                    Button {
                        SoundHapticEngine.shared.playDialTick()
                        withAnimation(.easeInOut(duration: 0.16)) {
                            if rackTab == tab {
                                isRackExpanded.toggle()
                            } else {
                                rackTab = tab
                                isRackExpanded = true
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(tab.rawValue)
                                .font(.system(size: 11.5, weight: isSelected ? .bold : .semibold))
                            if tabDotActive(for: tab) {
                                Circle()
                                    .fill(cameraManager.activeProfile.accentColor)
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .foregroundColor(isSelected ? .black : Color.white.opacity(0.76))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected ? cameraManager.activeProfile.accentColor : Color(hex: 0x1A1B20))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if isRackExpanded {
                switch rackTab {
                case .lens:
                    lensRackRow
                case .gel:
                    colorGelRackRow
                case .fx:
                    filmFxRackRow
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(hex: 0x121317))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.09), lineWidth: 0.8)
                )
        )
    }

    private func tabDotActive(for tab: AccessoryRackTab) -> Bool {
        switch tab {
        case .lens: return cameraManager.lensAccessory != .none
        case .gel: return cameraManager.flashGel != .none
        case .fx: return cameraManager.lightLeakStyle != .off || cameraManager.dustScratchesEnabled || cameraManager.frameOverride != .cameraDefault
        }
    }

    private var lensRackRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LensAccessory.allCases) { lens in
                    let isSelected = (cameraManager.lensAccessory == lens)
                    Button {
                        SoundHapticEngine.shared.playDialTick()
                        cameraManager.lensAccessory = lens
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: lens.iconName)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(isSelected ? .black : Color.white.opacity(0.84))
                                .frame(width: 38, height: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(isSelected ? cameraManager.activeProfile.accentColor : Color(hex: 0x1D1E24))
                                )

                            Text(lens.title)
                                .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                                .foregroundColor(isSelected ? cameraManager.activeProfile.accentColor : Color.white.opacity(0.65))
                        }
                        .frame(width: 56)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private var colorGelRackRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(FlashColorGel.allCases) { gel in
                    let isSelected = (cameraManager.flashGel == gel)
                    Button {
                        SoundHapticEngine.shared.playDialTick()
                        cameraManager.flashGel = gel
                    } label: {
                        VStack(spacing: 5) {
                            ZStack {
                                if gel == .none {
                                    Circle()
                                        .stroke(Color.white.opacity(0.35), lineWidth: 1.5)
                                        .frame(width: 32, height: 32)
                                        .overlay(
                                            Image(systemName: "nosign")
                                                .font(.system(size: 13))
                                                .foregroundColor(Color.white.opacity(0.65))
                                        )
                                } else {
                                    Circle()
                                        .fill(Color(hex: gel.hex))
                                        .frame(width: 32, height: 32)
                                        .shadow(color: Color(hex: gel.hex).opacity(isSelected ? 0.85 : 0.25), radius: isSelected ? 7 : 2)
                                }
                            }
                            .padding(3)
                            .overlay(
                                Circle()
                                    .stroke(isSelected ? Color.white : Color.clear, lineWidth: 1.6)
                            )

                            Text(gel.title)
                                .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                                .foregroundColor(isSelected ? .white : Color.white.opacity(0.62))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private var filmFxRackRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Light leak styles + Dust & Scratches
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    Text("漏光")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.45))

                    ForEach(LightLeakStyle.allCases) { style in
                        let active = (cameraManager.lightLeakStyle == style)
                        Button {
                            SoundHapticEngine.shared.playDialTick()
                            cameraManager.lightLeakStyle = style
                        } label: {
                            Text(style.title)
                                .font(.system(size: 11, weight: active ? .bold : .medium))
                                .foregroundColor(active ? .black : Color.white.opacity(0.75))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(active ? cameraManager.activeProfile.accentColor : Color(hex: 0x1E1F25))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Divider().frame(height: 16).background(Color.white.opacity(0.15))

                    Button {
                        SoundHapticEngine.shared.playButtonTap()
                        cameraManager.dustScratchesEnabled.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles.rectangle.stack")
                                .font(.system(size: 11))
                            Text("灰塵刮痕")
                                .font(.system(size: 11, weight: cameraManager.dustScratchesEnabled ? .bold : .medium))
                        }
                        .foregroundColor(cameraManager.dustScratchesEnabled ? .black : Color.white.opacity(0.75))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(cameraManager.dustScratchesEnabled ? cameraManager.activeProfile.accentColor : Color(hex: 0x1E1F25))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            // Frame override selector
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    Text("邊框")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.45))

                    ForEach(FrameOverrideMode.allCases) { mode in
                        let active = (cameraManager.frameOverride == mode)
                        Button {
                            SoundHapticEngine.shared.playDialTick()
                            cameraManager.frameOverride = mode
                        } label: {
                            Text(mode.title)
                                .font(.system(size: 11, weight: active ? .bold : .medium))
                                .foregroundColor(active ? .black : Color.white.opacity(0.75))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(active ? Color.white : Color(hex: 0x1E1F25))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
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
                                    .fill(isSelected ? Color.white : Color(hex: 0x17181C))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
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
                .fill(Color(hex: 0x141519))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(profile.accentColor.opacity(0.28), lineWidth: 0.8)
                )
        )
    }

    // MARK: - Skeuomorphic Camera Card

    private func cameraCard(for profile: CameraProfile) -> some View {
        let isSelected = (profile.id == cameraManager.activeProfile.id)
        let isFavorite = cameraManager.favoriteCameraIds.contains(profile.id)

        return ZStack(alignment: .topTrailing) {
            Button {
                SoundHapticEngine.shared.playDialTick()
                cameraManager.activeProfile = profile
                dismiss()
            } label: {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 5) {
                        if isSelected {
                            Circle()
                                .fill(profile.accentColor)
                                .frame(width: 5.5, height: 5.5)
                                .shadow(color: profile.accentColor, radius: 3)
                        }
                        Text(profile.eraTag)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundColor(isSelected ? .black : Color.white.opacity(0.60))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(isSelected ? profile.accentColor : Color.white.opacity(0.08))
                            .clipShape(Capsule())
                    }

                    HStack {
                        Spacer()
                        RetroCameraIllustration(profile: profile, compact: false)
                            .frame(height: 58)
                        Spacer()
                    }
                    .padding(.vertical, 2)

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
                        .fill(
                            LinearGradient(
                                colors: isSelected
                                    ? [Color(hex: 0x22232A), Color(hex: 0x16171C)]
                                    : [Color(hex: 0x17181D), Color(hex: 0x111216)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(
                                    isSelected ? profile.accentColor : Color.white.opacity(0.08),
                                    lineWidth: isSelected ? 1.5 : 0.8
                                )
                        )
                )
            }
            .buttonStyle(.plain)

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
