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
    @State private var lensAccessory: LensAccessory = .none
    @State private var flashGel: FlashColorGel = .none
    @State private var lightLeakStyle: LightLeakStyle = .off
    @State private var dustScratchesEnabled: Bool = false
    @State private var frameOverride: FrameOverrideMode = .cameraDefault
    @State private var whiteBalanceShift: Float = 0.0
    @State private var leakSeed: Int = Int.random(in: 0...9999)
    @State private var isRendering = false
    @State private var isSaving = false
    @State private var savedBanner: String? = nil

    init(photoStore: PhotoStore, initialProfile: CameraProfile) {
        self.photoStore = photoStore
        self.initialProfile = initialProfile
        let defaultProfile = initialProfile.isHalfFrame ? CameraProfile.allCameras[0] : initialProfile
        _selectedProfile = State(initialValue: defaultProfile)
    }

    private var singleShotProfiles: [CameraProfile] {
        CameraProfile.allCameras.filter { !$0.isHalfFrame }
    }

    private var previewRenderOptions: FilmRenderOptions {
        FilmRenderOptions(
            profile: selectedProfile,
            aspectRatio: aspectRatio,
            dateStamp: dateStamp,
            lightLeakEnabled: lightLeakStyle != .off,
            lightLeakSeed: leakSeed,
            grainMultiplier: 1.0,
            lensAccessory: lensAccessory,
            flashGel: flashGel,
            lightLeakStyle: lightLeakStyle,
            dustScratchesEnabled: dustScratchesEnabled,
            frameOverride: frameOverride,
            whiteBalanceShift: whiteBalanceShift
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: 0x09090B).ignoresSafeArea()

                VStack(spacing: 12) {
                    previewStage
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)

                    if sourceImage != nil {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                if !selectedProfile.locksAspectRatio && frameOverride == .cameraDefault && lensAccessory != .fisheye {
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
                                    title: lensAccessory == .none ? "鏡頭:原" : lensAccessory.title,
                                    icon: lensAccessory.iconName,
                                    isActive: lensAccessory != .none
                                ) {
                                    lensAccessory = nextCase(lensAccessory)
                                    regeneratePreview()
                                }

                                controlChip(
                                    title: flashGel == .none ? "色片:無" : flashGel.title,
                                    icon: "bolt.fill",
                                    isActive: flashGel != .none
                                ) {
                                    flashGel = nextCase(flashGel)
                                    regeneratePreview()
                                }

                                controlChip(
                                    title: lightLeakStyle == .off ? "漏光:關" : "漏光:\(lightLeakStyle.title)",
                                    icon: "sun.max.fill",
                                    isActive: lightLeakStyle != .off
                                ) {
                                    lightLeakStyle = lightLeakStyle.next
                                    if lightLeakStyle != .off {
                                        leakSeed = Int.random(in: 0...9999)
                                    }
                                    regeneratePreview()
                                }

                                controlChip(
                                    title: "刮痕",
                                    icon: "sparkles.rectangle.stack",
                                    isActive: dustScratchesEnabled
                                ) {
                                    dustScratchesEnabled.toggle()
                                    regeneratePreview()
                                }

                                controlChip(
                                    title: frameOverride == .cameraDefault ? "相框:預設" : frameOverride.title,
                                    icon: "photo.artframe",
                                    isActive: frameOverride != .cameraDefault
                                ) {
                                    frameOverride = nextCase(frameOverride)
                                    regeneratePreview()
                                }

                                controlChip(
                                    title: dateStamp.shortBadge,
                                    icon: "calendar",
                                    isActive: dateStamp != .off
                                ) {
                                    dateStamp = dateStamp.next
                                    regeneratePreview()
                                }

                                PhotosPicker(selection: $pickerItem, matching: .images) {
                                    Text("換照片")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.85))
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 7)
                                        .background(Color.white.opacity(0.1))
                                        .clipShape(Capsule())
                                }
                            }
                            .padding(.horizontal, 16)
                        }

                        // Compact WB Dial Slider
                        HStack(spacing: 10) {
                            Text("WB")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(Color.white.opacity(0.55))

                            Slider(
                                value: Binding(
                                    get: { Double(whiteBalanceShift) },
                                    set: { whiteBalanceShift = Float($0) }
                                ),
                                in: -1.0...1.0,
                                step: 0.1
                            ) { editing in
                                if !editing {
                                    regeneratePreview()
                                }
                            }
                            .tint(selectedProfile.accentColor)

                            Button {
                                whiteBalanceShift = 0.0
                                regeneratePreview()
                            } label: {
                                Text(abs(whiteBalanceShift) < 0.05 ? "AUTO" : "\(Int(round(6500 + Double(whiteBalanceShift) * 2400)))K")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(abs(whiteBalanceShift) < 0.05 ? Color.white.opacity(0.5) : selectedProfile.accentColor)
                                    .frame(width: 44)
                            }
                        }
                        .padding(.horizontal, 18)

                        FilmDialBar(activeProfile: $selectedProfile, cameras: singleShotProfiles)
                            .onChange(of: selectedProfile.id) { _ in
                                regeneratePreview()
                            }

                        Button {
                            developAndSave()
                        } label: {
                            HStack(spacing: 8) {
                                if isSaving {
                                    ProgressView().tint(.black)
                                }
                                Text(isSaving ? "沖印中..." : "套用 \(selectedProfile.code) 並儲存")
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
                            .background(Color.black.opacity(0.88))
                            .clipShape(Capsule())
                            .padding(.bottom, 96)
                    }
                    .transition(.opacity)
                }
            }
            .navigationTitle("相簿匯入沖印")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color(hex: 0x09090B), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("關閉") { dismiss() }
                        .foregroundColor(.white.opacity(0.75))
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

                if isRendering {
                    ProgressView()
                        .padding(14)
                        .background(Color.black.opacity(0.6))
                        .clipShape(Circle())
                }
            }
        } else {
            VStack(spacing: 18) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 42, weight: .light))
                    .foregroundColor(selectedProfile.accentColor)

                VStack(spacing: 6) {
                    Text("從相簿挑選照片套用 \(singleShotProfiles.count) 款底片")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                    Text("支援 3D LUT 底片調色、星芒／稜鏡／魚眼配件、閃燈色片與 6 種相紙邊框")
                        .font(.system(size: 12.5))
                        .foregroundColor(Color.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Text("選擇照片")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 12)
                        .background(selectedProfile.accentColor)
                        .clipShape(Capsule())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(hex: 0x141418))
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

    private func nextCase<T: CaseIterable & Equatable>(_ value: T) -> T {
        let all = Array(T.allCases)
        guard let idx = all.firstIndex(of: value) else { return all[0] }
        return all[(idx + 1) % all.count]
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
                await MainActor.run { self.isRendering = false }
            }
        }
    }

    private func regeneratePreview() {
        guard let source = sourceImage else { return }
        isRendering = true
        let previewSource = source.resizedToMaxDimension(1080)
        let options = previewRenderOptions

        Task {
            let rendered = await Task.detached(priority: .userInitiated) {
                FilmColorEngine.shared.developPhoto(previewSource, options: options, frameNumber: 12)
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
        let options = previewRenderOptions

        Task {
            let frameNo = await MainActor.run { photoStore.nextFrameNumber() }
            let fullDeveloped = await Task.detached(priority: .userInitiated) {
                FilmColorEngine.shared.developPhoto(source, options: options, frameNumber: frameNo)
            }.value

            await MainActor.run {
                _ = photoStore.saveCapturedPhoto(
                    developedImage: fullDeveloped,
                    originalImage: source,
                    options: options,
                    isDoubleExposure: false,
                    isHalfFrame: false,
                    isImported: true,
                    frameNumber: frameNo
                )
                self.isSaving = false
                SoundHapticEngine.shared.playSuccess()
                withAnimation {
                    self.savedBanner = "已沖印並存入底片相簿"
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    dismiss()
                }
            }
        }
    }
}
