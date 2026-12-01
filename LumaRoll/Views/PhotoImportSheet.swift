import SwiftUI
import PhotosUI

struct PhotoImportSheet: View {
    @ObservedObject var photoStore: PhotoStore
    let initialProfile: CameraProfile
    @Environment(\.dismiss) private var dismiss

    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var sourceImage: UIImage? = nil
    @State private var previewImage: UIImage? = nil
    @State private var selectedProfile: CameraProfile
    @State private var aspectRatio: AspectRatioMode = .fourThree
    @State private var dateStamp: DateStampMode = .todayShort
    @State private var lightLeakEnabled: Bool = false
    @State private var leakSeed: Int = Int.random(in: 0...9999)
    @State private var isRendering = false
    @State private var isSaving = false
    @State private var savedBanner: String? = nil

    init(photoStore: PhotoStore, initialProfile: CameraProfile) {
        self.photoStore = photoStore
        self.initialProfile = initialProfile
        let defaultProfile = initialProfile.recipe.isHalfFrame ? CameraProfile.allCameras[0] : initialProfile
        _selectedProfile = State(initialValue: defaultProfile)
    }

    private var singleShotProfiles: [CameraProfile] {
        CameraProfile.allCameras.filter { !$0.recipe.isHalfFrame }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: 0x0C0C0E).ignoresSafeArea()

                VStack(spacing: 14) {
                    // Main Photo Preview Stage
                    previewStage
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)

                    if sourceImage != nil {
                        // Quick Film Parameter Controls
                        HStack(spacing: 10) {
                            if !selectedProfile.recipe.isInstantFrame {
                                controlChip(
                                    title: aspectRatio.rawValue,
                                    icon: "aspectratio",
                                    isActive: true
                                ) {
                                    aspectRatio = aspectRatio.next
                                    regeneratePreview()
                                }
                            }

                            controlChip(
                                title: "日期 \(dateStamp.shortBadge)",
                                icon: "calendar",
                                isActive: dateStamp != .off
                            ) {
                                dateStamp = dateStamp.next
                                regeneratePreview()
                            }

                            controlChip(
                                title: "漏光",
                                icon: "sun.max.fill",
                                isActive: lightLeakEnabled
                            ) {
                                lightLeakEnabled.toggle()
                                if lightLeakEnabled {
                                    leakSeed = Int.random(in: 0...9999)
                                }
                                regeneratePreview()
                            }

                            Spacer()

                            PhotosPicker(selection: $pickerItem, matching: .images) {
                                Label("換照片", systemImage: "photo")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(Color.white.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(.horizontal, 16)

                        // Camera Film Strip Switcher
                        FilmDialBar(activeProfile: $selectedProfile, cameras: singleShotProfiles)
                            .onChange(of: selectedProfile.id) { _ in
                                regeneratePreview()
                            }

                        // Develop & Save Action Button
                        Button {
                            developAndSave()
                        } label: {
                            HStack(spacing: 8) {
                                if isSaving {
                                    ProgressView()
                                        .tint(.black)
                                } else {
                                    Image(systemName: "wand.and.stars")
                                }
                                Text(isSaving ? "暗房沖印中..." : "套用 \(selectedProfile.code) 並儲存")
                                    .font(.system(size: 15, weight: .bold))
                            }
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(selectedProfile.accentColor)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .disabled(isSaving || isRendering)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                    }
                }

                if let banner = savedBanner {
                    VStack {
                        Spacer()
                        Text(banner)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Color.black.opacity(0.85))
                            .overlay(Capsule().stroke(selectedProfile.accentColor.opacity(0.7), lineWidth: 1))
                            .clipShape(Capsule())
                            .padding(.bottom, 96)
                    }
                    .transition(.opacity)
                }
            }
            .navigationTitle("相簿照片沖印")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color(hex: 0x0C0C0E), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("關閉") { dismiss() }
                        .foregroundColor(.white.opacity(0.8))
                }
            }
            .onChange(of: pickerItem) { newItem in
                loadSelectedPhoto(from: newItem)
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var previewStage: some View {
        if let displayImg = previewImage ?? sourceImage {
            ZStack {
                Image(uiImage: displayImg)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: .black.opacity(0.55), radius: 14, y: 6)

                if isRendering {
                    ProgressView()
                        .padding(14)
                        .background(Color.black.opacity(0.65))
                        .clipShape(Circle())
                }
            }
        } else {
            VStack(spacing: 18) {
                Image(systemName: "photo.stack")
                    .font(.system(size: 46, weight: .light))
                    .foregroundColor(selectedProfile.accentColor)

                VStack(spacing: 6) {
                    Text("從相簿匯入照片套用底片濾鏡")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                    Text("支援即時預覽所有復古機型、拍立得相框、漏光與日期戳印")
                        .font(.system(size: 13))
                        .foregroundColor(Color.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                        Text("選擇 iPhone 相簿照片")
                            .font(.system(size: 15, weight: .bold))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 13)
                    .background(selectedProfile.accentColor)
                    .clipShape(Capsule())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(hex: 0x16161A))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )
            )
        }
    }

    private func controlChip(title: String, icon: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button {
            SoundHapticEngine.shared.playButtonTap()
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
            }
            .foregroundColor(isActive ? .black : Color.white.opacity(0.75))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(isActive ? selectedProfile.accentColor : Color.white.opacity(0.1))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func loadSelectedPhoto(from item: PhotosPickerItem?) {
        guard let item = item else { return }
        isRendering = true
        Task {
            if let data = try? await item.loadTransferable(type: Data.self),
               let img = UIImage(data: data) {
                let clean = img.normalizedUpOrientation()
                await MainActor.run {
                    self.sourceImage = clean
                    self.regeneratePreview()
                }
            } else {
                await MainActor.run {
                    self.isRendering = false
                }
            }
        }
    }

    private func regeneratePreview() {
        guard let source = sourceImage else { return }
        isRendering = true
        let previewSource = source.resizedToMaxDimension(1080)
        let options = FilmRenderOptions(
            profile: selectedProfile,
            aspectRatio: aspectRatio,
            dateStamp: dateStamp,
            lightLeakEnabled: lightLeakEnabled,
            lightLeakSeed: leakSeed,
            grainMultiplier: 1.0
        )

        Task {
            let rendered = await Task.detached(priority: .userInitiated) {
                FilmColorEngine.shared.developPhoto(previewSource, options: options)
            }.value
            await MainActor.run {
                self.previewImage = rendered
                self.isRendering = false
            }
        }
    }

    private func developAndSave() {
        guard let source = sourceImage else { return }
        isSaving = true
        let options = FilmRenderOptions(
            profile: selectedProfile,
            aspectRatio: aspectRatio,
            dateStamp: dateStamp,
            lightLeakEnabled: lightLeakEnabled,
            lightLeakSeed: leakSeed,
            grainMultiplier: 1.0
        )

        Task {
            let fullDeveloped = await Task.detached(priority: .userInitiated) {
                FilmColorEngine.shared.developPhoto(source, options: options)
            }.value

            await MainActor.run {
                _ = photoStore.saveCapturedPhoto(
                    developedImage: fullDeveloped,
                    originalImage: source,
                    options: options,
                    isDoubleExposure: false,
                    isHalfFrame: false,
                    isImported: true
                )
                self.isSaving = false
                SoundHapticEngine.shared.playSuccess()
                withAnimation {
                    self.savedBanner = "已沖印並存入底片相簿"
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                    dismiss()
                }
            }
        }
    }
}
