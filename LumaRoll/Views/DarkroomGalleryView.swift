import SwiftUI

struct DarkroomGalleryView: View {
    @ObservedObject var photoStore: PhotoStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPhoto: CapturedPhoto? = nil

    private let columns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: 0x09090B).ignoresSafeArea()

                if photoStore.photos.isEmpty {
                    emptyDarkroomView
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            rollSummaryHeader

                            LazyVGrid(columns: columns, spacing: 6) {
                                ForEach(photoStore.photos) { photo in
                                    Button {
                                        SoundHapticEngine.shared.playButtonTap()
                                        selectedPhoto = photo
                                    } label: {
                                        DarkroomGridTile(photo: photo, photoStore: photoStore)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                        .padding(.bottom, 28)
                    }
                }
            }
            .navigationTitle("暗房底片捲")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color(hex: 0x09090B), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Color(hex: 0xFF7A2F))
                }
            }
            .fullScreenCover(item: $selectedPhoto) { photo in
                DarkroomPhotoInspector(
                    initialPhoto: photo,
                    photoStore: photoStore
                )
            }
        }
        .preferredColorScheme(.dark)
    }

    private var rollSummaryHeader: some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: "film.stack")
                    .foregroundColor(Color(hex: 0xFF7A2F))
                Text("FILM ROLL • 共 \(photoStore.photos.count) 張底片")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(Color.white.opacity(0.84))
            }
            Spacer()
            Text("點按檢視或重沖")
                .font(.system(size: 11))
                .foregroundColor(Color.white.opacity(0.45))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(hex: 0x141519))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private var emptyDarkroomView: some View {
        VStack(spacing: 14) {
            Image(systemName: "film")
                .font(.system(size: 44, weight: .light))
                .foregroundColor(Color(hex: 0xFF7A2F).opacity(0.85))
            Text("底片捲還是空的")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
            Text("回到相機按下快門，或從相簿匯入照片開始沖印你的第一捲復古底片。")
                .font(.system(size: 13))
                .foregroundColor(Color.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }
}

private struct DarkroomGridTile: View {
    let photo: CapturedPhoto
    @ObservedObject var photoStore: PhotoStore
    @State private var thumb: UIImage? = nil

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Rectangle()
                .fill(Color(hex: 0x16171B))
                .aspectRatio(0.82, contentMode: .fit)
                .overlay {
                    if let thumb = thumb {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                    }
                }
                .clipped()

            if photo.hasOpticalAccessoryBadge {
                VStack {
                    HStack {
                        Spacer()
                        Image(systemName: "sparkles")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(Color(hex: 0xFFE3B3))
                            .padding(4)
                            .background(Color.black.opacity(0.55))
                            .clipShape(Circle())
                    }
                    Spacer()
                }
                .padding(5)
            }

            LinearGradient(
                colors: [Color.black.opacity(0.78), Color.clear],
                startPoint: .bottom,
                endPoint: .top
            )
            .frame(height: 36)

            HStack {
                Text(photo.cameraCode)
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .foregroundColor(photo.profile.accentColor)
                    .lineLimit(1)
                Spacer()
                Text(String(format: "#%02d", photo.frameNumber))
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundColor(Color.white.opacity(0.72))
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.white.opacity(0.11), lineWidth: 0.7)
        )
        .onAppear {
            if thumb == nil {
                thumb = photoStore.loadThumbnail(for: photo, maxPixelSize: 380)
            }
        }
    }
}

// MARK: - Full-Screen Photo Inspector (Compare / Re-Develop / Export / Share)

private struct DarkroomPhotoInspector: View {
    @State private var photo: CapturedPhoto
    @ObservedObject var photoStore: PhotoStore
    @Environment(\.dismiss) private var dismiss

    @State private var developedImage: UIImage? = nil
    @State private var originalImage: UIImage? = nil
    @State private var showingOriginal = false
    @State private var showRedevelopDrawer = false

    @State private var redevelopProfile: CameraProfile
    @State private var redevelopDateStamp: DateStampMode
    @State private var redevelopLeakStyle: LightLeakStyle
    @State private var redevelopLens: LensAccessory
    @State private var redevelopGel: FlashColorGel
    @State private var redevelopDust: Bool
    @State private var redevelopFrame: FrameOverrideMode
    @State private var redevelopWB: Float

    @State private var isProcessing = false
    @State private var toastText: String? = nil
    @State private var confirmDelete = false

    init(initialPhoto: CapturedPhoto, photoStore: PhotoStore) {
        self._photo = State(initialValue: initialPhoto)
        self.photoStore = photoStore
        self._redevelopProfile = State(initialValue: initialPhoto.profile)
        self._redevelopDateStamp = State(initialValue: initialPhoto.dateStamp)
        self._redevelopLeakStyle = State(initialValue: initialPhoto.lightLeakStyle)
        self._redevelopLens = State(initialValue: initialPhoto.lensAccessory)
        self._redevelopGel = State(initialValue: initialPhoto.flashGel)
        self._redevelopDust = State(initialValue: initialPhoto.hasDustScratches)
        self._redevelopFrame = State(initialValue: initialPhoto.frameOverride)
        self._redevelopWB = State(initialValue: initialPhoto.wbShift)
    }

    private var canRedevelop: Bool {
        photo.originalFilename != nil && !photo.isHalfFrame && !photo.isDoubleExposure
    }

    private var singleShotCameras: [CameraProfile] {
        CameraProfile.allCameras.filter { !$0.isHalfFrame }
    }

    var body: some View {
        ZStack {
            Color(hex: 0x08080A).ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                Spacer(minLength: 8)

                ZStack {
                    if let displayImg = (showingOriginal ? originalImage : developedImage) ?? developedImage {
                        Image(uiImage: displayImg)
                            .resizable()
                            .scaledToFit()
                            .padding(.horizontal, 12)
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { _ in
                                        if originalImage != nil && !showingOriginal {
                                            showingOriginal = true
                                        }
                                    }
                                    .onEnded { _ in
                                        showingOriginal = false
                                    }
                            )
                    } else {
                        ProgressView().tint(.white)
                    }

                    if showingOriginal {
                        VStack {
                            Text("原圖對比 ORIGINAL")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(.black)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.9))
                                .clipShape(Capsule())
                                .padding(.top, 12)
                            Spacer()
                        }
                    }

                    if isProcessing {
                        ProgressView("暗房重新沖印中...")
                            .padding(16)
                            .background(Color.black.opacity(0.84))
                            .cornerRadius(12)
                            .tint(.white)
                            .foregroundColor(.white)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if originalImage != nil && !showRedevelopDrawer {
                    Text("長按照片可對比未套濾鏡原圖")
                        .font(.system(size: 11))
                        .foregroundColor(Color.white.opacity(0.42))
                        .padding(.bottom, 8)
                }

                if showRedevelopDrawer && canRedevelop {
                    redevelopPanel
                } else {
                    bottomActionBar
                }
            }

            if let toast = toastText {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.88))
                        .overlay(Capsule().stroke(photo.profile.accentColor.opacity(0.75), lineWidth: 1))
                        .clipShape(Capsule())
                        .padding(.bottom, 100)
                }
                .transition(.opacity)
            }
        }
        .onAppear {
            developedImage = photoStore.loadDevelopedImage(for: photo)
            originalImage = photoStore.loadOriginalImage(for: photo)
        }
        .confirmationDialog("確定要刪除這張底片嗎？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("永久刪除", role: .destructive) {
                photoStore.deletePhoto(photo)
                dismiss()
            }
            Button("取消", role: .cancel) {}
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.1))
                    .clipShape(Circle())
            }

            Spacer()

            VStack(spacing: 2) {
                HStack(spacing: 6) {
                    Text(photo.cameraCode)
                        .font(.system(size: 13, weight: .heavy, design: .monospaced))
                        .foregroundColor(photo.profile.accentColor)
                    Text(String(format: "#%03d", photo.frameNumber))
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.6))
                }
                Text(photo.formattedCreatedDate)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(Color.white.opacity(0.45))
            }

            Spacer()

            Button {
                confirmDelete = true
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Color(hex: 0xFF5A52))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var bottomActionBar: some View {
        HStack(spacing: 12) {
            Button {
                guard let img = developedImage else { return }
                SoundHapticEngine.shared.playButtonTap()
                photoStore.exportToSystemPhotoLibrary(img) { ok in
                    showToast(ok ? "已儲存至 iPhone 相簿" : "請在系統設定允許照片寫入權限")
                }
            } label: {
                actionPill(icon: "square.and.arrow.down", title: "存到相簿")
            }

            if canRedevelop {
                Button {
                    SoundHapticEngine.shared.playButtonTap()
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showRedevelopDrawer = true
                    }
                } label: {
                    actionPill(icon: "camera.filters", title: "換底片重沖", highlight: true)
                }
            }

            ShareLink(item: photoStore.developedFileURL(for: photo)) {
                actionPill(icon: "square.and.arrow.up", title: "分享")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color(hex: 0x121215))
    }

    private func actionPill(icon: String, title: String, highlight: Bool = false) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
            Text(title)
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundColor(highlight ? .black : .white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(highlight ? photo.profile.accentColor : Color.white.opacity(0.1))
        )
    }

    private var redevelopPanel: some View {
        VStack(spacing: 11) {
            HStack {
                Text("暗房重沖 RE-DEVELOP")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(Color.white.opacity(0.6))
                Spacer()
                Button("取消") {
                    withAnimation { showRedevelopDrawer = false }
                }
                .font(.system(size: 13))
                .foregroundColor(Color.white.opacity(0.75))
            }
            .padding(.horizontal, 16)

            FilmDialBar(activeProfile: $redevelopProfile, cameras: singleShotCameras)

            // Cycleable optical & analog chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    redevChip(
                        icon: redevelopLens.iconName,
                        title: redevelopLens == .none ? "鏡頭:原" : redevelopLens.title,
                        active: redevelopLens != .none
                    ) {
                        redevelopLens = nextCase(redevelopLens)
                    }

                    redevChip(
                        icon: "bolt.fill",
                        title: redevelopGel == .none ? "色片:無" : redevelopGel.title,
                        active: redevelopGel != .none
                    ) {
                        redevelopGel = nextCase(redevelopGel)
                    }

                    redevChip(
                        icon: "sun.max.fill",
                        title: redevelopLeakStyle == .off ? "漏光:關" : "漏光:\(redevelopLeakStyle.title)",
                        active: redevelopLeakStyle != .off
                    ) {
                        redevelopLeakStyle = redevelopLeakStyle.next
                    }

                    redevChip(
                        icon: "sparkles.rectangle.stack",
                        title: "刮痕",
                        active: redevelopDust
                    ) {
                        redevelopDust.toggle()
                    }

                    redevChip(
                        icon: "photo.artframe",
                        title: redevelopFrame == .cameraDefault ? "相框:預設" : redevelopFrame.title,
                        active: redevelopFrame != .cameraDefault
                    ) {
                        redevelopFrame = nextCase(redevelopFrame)
                    }

                    redevChip(
                        icon: "calendar",
                        title: "日期 \(redevelopDateStamp.shortBadge)",
                        active: redevelopDateStamp != .off
                    ) {
                        redevelopDateStamp = redevelopDateStamp.next
                    }
                }
                .padding(.horizontal, 16)
            }

            // WB + Apply Row
            HStack(spacing: 10) {
                Text("WB")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(Color.white.opacity(0.55))

                Slider(
                    value: Binding(
                        get: { Double(redevelopWB) },
                        set: { redevelopWB = Float($0) }
                    ),
                    in: -1.0...1.0,
                    step: 0.1
                )
                .tint(redevelopProfile.accentColor)

                Button {
                    redevelopWB = 0.0
                } label: {
                    Text(abs(redevelopWB) < 0.05 ? "AUTO" : "\(Int(round(6500 + Double(redevelopWB) * 2400)))K")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(abs(redevelopWB) < 0.05 ? Color.white.opacity(0.5) : redevelopProfile.accentColor)
                        .frame(width: 44)
                }

                Button {
                    applyRedevelop()
                } label: {
                    Text("套用重沖")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(redevelopProfile.accentColor)
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 13)
        .background(Color(hex: 0x131418))
    }

    private func redevChip(icon: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            SoundHapticEngine.shared.playDialTick()
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
            }
            .foregroundColor(active ? .black : .white.opacity(0.8))
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(active ? redevelopProfile.accentColor : Color.white.opacity(0.1))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func nextCase<T: CaseIterable & Equatable>(_ value: T) -> T {
        let all = Array(T.allCases)
        guard let idx = all.firstIndex(of: value) else { return all[0] }
        return all[(idx + 1) % all.count]
    }

    private func applyRedevelop() {
        isProcessing = true
        let currentPhoto = photo
        let options = FilmRenderOptions(
            profile: redevelopProfile,
            aspectRatio: currentPhoto.aspectRatio,
            dateStamp: redevelopDateStamp,
            lightLeakEnabled: redevelopLeakStyle != .off,
            lightLeakSeed: Int.random(in: 0...9999),
            grainMultiplier: 1.0,
            captureDate: currentPhoto.createdAt,
            lensAccessory: redevelopLens,
            flashGel: redevelopGel,
            lightLeakStyle: redevelopLeakStyle,
            dustScratchesEnabled: redevelopDust,
            frameOverride: redevelopFrame,
            whiteBalanceShift: redevelopWB
        )

        Task {
            let updated = await MainActor.run {
                photoStore.redevelopPhoto(currentPhoto, options: options)
            }
            await MainActor.run {
                if let updated = updated {
                    self.photo = updated
                    self.developedImage = photoStore.loadDevelopedImage(for: updated)
                    SoundHapticEngine.shared.playSuccess()
                    showToast("已用 \(redevelopProfile.code) 重新沖印")
                }
                self.isProcessing = false
                withAnimation { self.showRedevelopDrawer = false }
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toastText = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation { toastText = nil }
        }
    }
}
