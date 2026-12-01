import SwiftUI
import UIKit

struct MainCameraView: View {
    @StateObject private var cameraManager = CameraManager()
    @StateObject private var photoStore = PhotoStore()
    @Environment(\.scenePhase) private var scenePhase

    @State private var showCameraShelf = false
    @State private var showDarkroomGallery = false
    @State private var showPhotoImport = false
    @State private var showExposureSlider = false
    @State private var focusReticlePoint: CGPoint? = nil
    @State private var focusHideTask: DispatchWorkItem? = nil

    private var effectiveViewfinderRatio: CGFloat {
        if cameraManager.activeProfile.recipe.isHalfFrame {
            return 2.0 / 3.0
        }
        if cameraManager.activeProfile.recipe.isInstantFrame {
            return 4.0 / 5.0
        }
        return cameraManager.aspectRatio.portraitWidthToHeight
    }

    private var pendingShutterBadge: String? {
        if cameraManager.pendingHalfFrameFirst != nil {
            return "2/2"
        }
        if cameraManager.pendingDoubleExposureFirst != nil {
            return "2/2"
        }
        return nil
    }

    var body: some View {
        ZStack {
            // Anodized matte camera body backdrop
            Color(hex: 0x0B0B0D).ignoresSafeArea()

            VStack(spacing: 0) {
                topHardwareToolbar
                    .padding(.top, 4)

                // Center Optical Viewfinder Stage
                viewfinderStage
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)

                // Lens Zoom, EV Bias & Flip Camera Strip
                lensControlStrip
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)

                // Quick 8-Camera Film Dial
                FilmDialBar(
                    activeProfile: $cameraManager.activeProfile,
                    cameras: CameraProfile.allCameras
                )
                .padding(.bottom, 12)

                // Bottom Tactile Shutter & Camera Body Deck
                bottomShutterDeck
                    .padding(.horizontal, 20)
                    .padding(.bottom, 14)
            }

            // Toast notification banner
            if let toast = cameraManager.statusToast {
                VStack {
                    Text(toast)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.84))
                        .overlay(
                            Capsule()
                                .stroke(cameraManager.activeProfile.accentColor.opacity(0.7), lineWidth: 1)
                        )
                        .clipShape(Capsule())
                        .padding(.top, 64)
                    Spacer()
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                .allowsHitTesting(false)
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(false)
        .onAppear {
            cameraManager.photoStore = photoStore
            cameraManager.checkPermissionsAndStart()
        }
        .onChange(of: scenePhase) { newPhase in
            switch newPhase {
            case .active:
                cameraManager.startSession()
            case .background, .inactive:
                cameraManager.stopSession()
            @unknown default:
                break
            }
        }
        .sheet(isPresented: $showCameraShelf) {
            CameraShelfView(cameraManager: cameraManager, photoStore: photoStore)
        }
        .sheet(isPresented: $showDarkroomGallery) {
            DarkroomGalleryView(photoStore: photoStore)
        }
        .sheet(isPresented: $showPhotoImport) {
            PhotoImportSheet(
                photoStore: photoStore,
                initialProfile: cameraManager.activeProfile
            )
        }
    }

    // MARK: - Top Hardware Toolbar

    private var topHardwareToolbar: some View {
        HStack(spacing: 0) {
            // Flash
            toolbarButton(
                icon: cameraManager.flashPreference.iconName,
                label: cameraManager.flashPreference.rawValue,
                isActive: cameraManager.flashPreference != .off
            ) {
                SoundHapticEngine.shared.playButtonTap()
                cameraManager.flashPreference = cameraManager.flashPreference.next
            }

            // Aspect Ratio
            toolbarButton(
                icon: "aspectratio",
                label: aspectButtonLabel,
                isActive: true
            ) {
                SoundHapticEngine.shared.playButtonTap()
                if cameraManager.activeProfile.recipe.isHalfFrame {
                    cameraManager.showToast("HALF 35 固定為半格 2:3 雙連幅")
                } else if cameraManager.activeProfile.recipe.isInstantFrame {
                    cameraManager.showToast("INST C 固定為經典拍立得相紙比例")
                } else {
                    cameraManager.aspectRatio = cameraManager.aspectRatio.next
                }
            }

            // Quartz Date Stamp
            toolbarButton(
                icon: "calendar",
                label: cameraManager.dateStamp.shortBadge,
                isActive: cameraManager.dateStamp != .off,
                activeColor: Color(hex: 0xFF6B2B)
            ) {
                SoundHapticEngine.shared.playButtonTap()
                cameraManager.dateStamp = cameraManager.dateStamp.next
            }

            // Random Light Leak
            toolbarButton(
                icon: "sun.max.fill",
                label: "漏光",
                isActive: cameraManager.lightLeakEnabled,
                activeColor: Color(hex: 0xFF8A3D)
            ) {
                SoundHapticEngine.shared.playButtonTap()
                cameraManager.lightLeakEnabled.toggle()
            }

            // Double Exposure
            toolbarButton(
                icon: "square.on.square",
                label: "重曝",
                isActive: cameraManager.doubleExposureEnabled && !cameraManager.activeProfile.recipe.isHalfFrame
            ) {
                SoundHapticEngine.shared.playButtonTap()
                if cameraManager.activeProfile.recipe.isHalfFrame {
                    cameraManager.showToast("半格相機模式不支援同時雙重曝光")
                } else {
                    cameraManager.doubleExposureEnabled.toggle()
                    if cameraManager.doubleExposureEnabled {
                        cameraManager.showToast("已開啟雙重曝光：連拍兩張自動疊影")
                    }
                }
            }

            // Self Timer
            toolbarButton(
                icon: "timer",
                label: cameraManager.timerMode.label,
                isActive: cameraManager.timerMode != .off
            ) {
                SoundHapticEngine.shared.playButtonTap()
                cameraManager.timerMode = cameraManager.timerMode.next
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(
            Color(hex: 0x131316)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.white.opacity(0.07)).frame(height: 0.7)
                }
        )
    }

    private var aspectButtonLabel: String {
        if cameraManager.activeProfile.recipe.isHalfFrame { return "HALF" }
        if cameraManager.activeProfile.recipe.isInstantFrame { return "INST" }
        return cameraManager.aspectRatio.rawValue
    }

    private func toolbarButton(
        icon: String,
        label: String,
        isActive: Bool,
        activeColor: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let tint = isActive ? (activeColor ?? cameraManager.activeProfile.accentColor) : Color.white.opacity(0.52)
        return Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                Text(label)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
            }
            .foregroundColor(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Optical Viewfinder Stage

    private var viewfinderStage: some View {
        GeometryReader { geo in
            let fitted = fitSize(container: geo.size, widthToHeight: effectiveViewfinderRatio)

            ZStack {
                if cameraManager.authState == .denied {
                    permissionDeniedCard
                        .frame(width: fitted.width, height: fitted.height)
                } else {
                    ZStack {
                        // Real-time GPU Metal Film Preview
                        MetalCameraPreview(bridge: cameraManager.previewBridge) { tapPoint, viewSize in
                            guard viewSize.width > 0, viewSize.height > 0 else { return }
                            let normalized = CGPoint(
                                x: max(0, min(1, tapPoint.x / viewSize.width)),
                                y: max(0, min(1, tapPoint.y / viewSize.height))
                            )
                            cameraManager.focusAndExpose(atNormalizedPoint: normalized)
                            showFocusReticle(at: tapPoint)
                        }

                        // Double Exposure translucent ghost overlay
                        if let firstExposure = cameraManager.pendingDoubleExposureFirst {
                            Image(uiImage: firstExposure)
                                .resizable()
                                .scaledToFill()
                                .frame(width: fitted.width, height: fitted.height)
                                .clipped()
                                .opacity(0.36)
                                .blendMode(.screen)
                                .allowsHitTesting(false)
                        }

                        // Rule-of-thirds vintage ground glass grid
                        if cameraManager.showGrid {
                            viewfinderGrid
                                .allowsHitTesting(false)
                        }

                        // Optical viewfinder corner marks & subtle telemetry
                        viewfinderHUD(frameSize: fitted)

                        // Focus reticle
                        if let pt = focusReticlePoint {
                            FocusReticleView(
                                position: pt,
                                accentColor: cameraManager.activeProfile.accentColor
                            )
                        }

                        // Mechanical shutter curtain blink
                        if cameraManager.shutterBlinkTrigger {
                            Color.black
                                .transition(.opacity)
                                .allowsHitTesting(false)
                        }

                        // Countdown big overlay
                        if let sec = cameraManager.countdownRemaining {
                            Text("\(sec)")
                                .font(.system(size: 86, weight: .black, design: .monospaced))
                                .foregroundColor(cameraManager.activeProfile.accentColor)
                                .shadow(color: .black.opacity(0.7), radius: 12)
                                .transition(.scale.combined(with: .opacity))
                        }

                        // Developing badge
                        if cameraManager.isDeveloping {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .tint(.white)
                                    .scaleEffect(0.85)
                                Text("底片沖印中...")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.black.opacity(0.75))
                            .clipShape(Capsule())
                        }
                    }
                    .frame(width: fitted.width, height: fitted.height)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.16), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.65), radius: 14, y: 5)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func viewfinderHUD(frameSize: CGSize) -> some View {
        VStack {
            // Top telemetry bar inside viewfinder
            HStack(alignment: .top) {
                // Pending Half-Frame or Double-Exposure thumbnail pill
                if let firstHalf = cameraManager.pendingHalfFrameFirst {
                    pendingFramePill(image: firstHalf, title: "半格 1/2")
                } else if let firstDbl = cameraManager.pendingDoubleExposureFirst {
                    pendingFramePill(image: firstDbl, title: "重曝 1/2")
                } else {
                    // Active film badge
                    HStack(spacing: 5) {
                        Circle()
                            .fill(cameraManager.activeProfile.accentColor)
                            .frame(width: 6, height: 6)
                        Text("\(cameraManager.activeProfile.code) • \(cameraManager.activeProfile.isoLabel)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.9))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.45))
                    .clipShape(Capsule())
                }

                Spacer()

                // Roll exposure counter
                let rollCount = (photoStore.totalFrameCounter % 36)
                Text(String(format: "EXP %02d/36", rollCount))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(hex: 0xFF9F4A))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.45))
                    .clipShape(Capsule())
            }
            .padding(10)

            Spacer()

            // Bottom right live quartz date preview when enabled
            if let stamp = cameraManager.dateStamp.formattedText() {
                HStack {
                    Spacer()
                    Text(stamp)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(hex: 0xFF7B33).opacity(0.92))
                        .shadow(color: Color(hex: 0xFF2E00).opacity(0.85), radius: 5)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 10)
                }
                .allowsHitTesting(false)
            }
        }
    }

    private func pendingFramePill(image: UIImage, title: String) -> some View {
        HStack(spacing: 7) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 24, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 4))

            Text(title)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(.white)

            Button {
                cameraManager.cancelPendingMultiShot()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(Color.white.opacity(0.8))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.72))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(cameraManager.activeProfile.accentColor.opacity(0.7), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var viewfinderGrid: some View {
        GeometryReader { g in
            Path { path in
                let w = g.size.width
                let h = g.size.height
                path.move(to: CGPoint(x: w / 3, y: 0))
                path.addLine(to: CGPoint(x: w / 3, y: h))
                path.move(to: CGPoint(x: 2 * w / 3, y: 0))
                path.addLine(to: CGPoint(x: 2 * w / 3, y: h))
                path.move(to: CGPoint(x: 0, y: h / 3))
                path.addLine(to: CGPoint(x: w, y: h / 3))
                path.move(to: CGPoint(x: 0, y: 2 * h / 3))
                path.addLine(to: CGPoint(x: w, y: 2 * h / 3))
            }
            .stroke(Color.white.opacity(0.18), lineWidth: 0.6)
        }
    }

    private var permissionDeniedCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.metering.unknown")
                .font(.system(size: 40))
                .foregroundColor(cameraManager.activeProfile.accentColor)
            Text("需要相機權限才能拍攝")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
            Text("請前往 iPhone「設定 > LumaRoll」開啟相機權限，或點擊左下角匯入相簿照片套用底片濾鏡。")
                .font(.system(size: 12))
                .foregroundColor(Color.white.opacity(0.62))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("前往系統設定")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(cameraManager.activeProfile.accentColor)
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0x16161A))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Lens Zoom, EV Bias & Flip Strip

    private var lensControlStrip: some View {
        VStack(spacing: 6) {
            if showExposureSlider {
                HStack(spacing: 10) {
                    Image(systemName: "sun.min")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.6))

                    Slider(
                        value: Binding(
                            get: { Double(cameraManager.exposureBias) },
                            set: { cameraManager.setExposureBias(Float($0)) }
                        ),
                        in: -2.0...2.0,
                        step: 0.1
                    )
                    .tint(cameraManager.activeProfile.accentColor)

                    Text(String(format: "%+.1f EV", cameraManager.exposureBias))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(cameraManager.activeProfile.accentColor)
                        .frame(width: 48, alignment: .trailing)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color(hex: 0x17171C))
                .clipShape(Capsule())
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack {
                // EV Exposure button
                Button {
                    SoundHapticEngine.shared.playButtonTap()
                    withAnimation(.easeInOut(duration: 0.18)) {
                        showExposureSlider.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plusminus.circle")
                            .font(.system(size: 12, weight: .semibold))
                        Text(abs(cameraManager.exposureBias) < 0.05 ? "EV" : String(format: "%+.1f", cameraManager.exposureBias))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                    }
                    .foregroundColor(showExposureSlider || abs(cameraManager.exposureBias) >= 0.05 ? cameraManager.activeProfile.accentColor : Color.white.opacity(0.68))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(hex: 0x17171C))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Spacer()

                // Zoom Lens Pills
                if !cameraManager.isUsingFrontCamera {
                    HStack(spacing: 4) {
                        if cameraManager.supportsUltraWide {
                            zoomButton(label: "0.5×", factor: 0.5)
                        }
                        zoomButton(label: "1×", factor: 1.0)
                        zoomButton(label: "2×", factor: 2.0)
                    }
                    .padding(3)
                    .background(Color(hex: 0x17171C))
                    .clipShape(Capsule())
                }

                Spacer()

                // Flip Camera button
                Button {
                    cameraManager.toggleCameraPosition()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(width: 34, height: 28)
                        .background(Color(hex: 0x17171C))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func zoomButton(label: String, factor: CGFloat) -> some View {
        let isSelected = abs(cameraManager.currentDisplayZoom - factor) < 0.25
        return Button {
            cameraManager.setDisplayZoom(factor)
        } label: {
            Text(label)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(isSelected ? .black : Color.white.opacity(0.7))
                .frame(width: 38, height: 24)
                .background(isSelected ? cameraManager.activeProfile.accentColor : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Shutter & Tactile Camera Deck

    private var bottomShutterDeck: some View {
        HStack(alignment: .center) {
            // Left: Darkroom Gallery Thumbnail + Import Button
            HStack(spacing: 10) {
                Button {
                    SoundHapticEngine.shared.playButtonTap()
                    showDarkroomGallery = true
                } label: {
                    ZStack(alignment: .topTrailing) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(hex: 0x1A1A1F))
                            .frame(width: 50, height: 56)
                            .overlay {
                                if let thumb = photoStore.latestThumbnail {
                                    Image(uiImage: thumb)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 50, height: 56)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                } else {
                                    Image(systemName: "film.stack")
                                        .font(.system(size: 18))
                                        .foregroundColor(Color.white.opacity(0.45))
                                }
                            }
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
                            )

                        if photoStore.photos.count > 0 {
                            Text("\(photoStore.photos.count)")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundColor(.black)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(cameraManager.activeProfile.accentColor)
                                .clipShape(Capsule())
                                .offset(x: 6, y: -5)
                        }
                    }
                }
                .buttonStyle(.plain)

                Button {
                    SoundHapticEngine.shared.playButtonTap()
                    showPhotoImport = true
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "photo.badge.plus")
                            .font(.system(size: 16, weight: .semibold))
                        Text("匯入")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundColor(Color.white.opacity(0.82))
                    .frame(width: 42, height: 50)
                    .background(Color(hex: 0x18181D))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Center: Knurled Mechanical Shutter Button
            ShutterButton(
                accentColor: cameraManager.activeProfile.accentColor,
                isBusy: cameraManager.isCapturing || cameraManager.isDeveloping,
                isCountdownActive: cameraManager.countdownRemaining != nil,
                pendingStepBadge: pendingShutterBadge
            ) {
                cameraManager.triggerShutter()
            }

            // Right: Tactile Camera Body Drawer Button (Dazz signature)
            Button {
                SoundHapticEngine.shared.playDialTick()
                showCameraShelf = true
            } label: {
                VStack(spacing: 4) {
                    RetroCameraIllustration(profile: cameraManager.activeProfile, compact: true)
                        .frame(width: 60, height: 42)
                    Text(cameraManager.activeProfile.code)
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .foregroundColor(cameraManager.activeProfile.accentColor)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(hex: 0x18181D))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(cameraManager.activeProfile.accentColor.opacity(0.45), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    // MARK: - Helpers

    private func fitSize(container: CGSize, widthToHeight: CGFloat) -> CGSize {
        guard container.width > 0, container.height > 0, widthToHeight > 0 else {
            return CGSize(width: 300, height: 400)
        }
        let containerRatio = container.width / container.height
        if containerRatio > widthToHeight {
            let h = container.height
            return CGSize(width: h * widthToHeight, height: h)
        } else {
            let w = container.width
            return CGSize(width: w, height: w / widthToHeight)
        }
    }

    private func showFocusReticle(at point: CGPoint) {
        focusHideTask?.cancel()
        withAnimation(.easeOut(duration: 0.14)) {
            focusReticlePoint = point
        }
        let task = DispatchWorkItem {
            withAnimation(.easeIn(duration: 0.25)) {
                focusReticlePoint = nil
            }
        }
        focusHideTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.25, execute: task)
    }
}
