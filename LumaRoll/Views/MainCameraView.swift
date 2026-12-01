import SwiftUI
import UIKit

struct MainCameraView: View {
    @StateObject private var cameraManager = CameraManager()
    @StateObject private var photoStore = PhotoStore()
    @Environment(\.scenePhase) private var scenePhase

    @State private var showCameraShelf = false
    @State private var showDarkroomGallery = false
    @State private var showPhotoImport = false
    @State private var showAccessoryTray = false
    @State private var focusReticlePoint: CGPoint? = nil
    @State private var focusHideTask: DispatchWorkItem? = nil

    private var effectiveViewfinderRatio: CGFloat {
        if cameraManager.activeProfile.isFisheye {
            return 1.0
        }
        switch cameraManager.activeProfile.lutSpec.frameStyle {
        case .halfFrameDiptych, .filmSprocket135:
            return 2.0 / 3.0
        case .instantPolaroid:
            return 4.0 / 4.6
        case .instaxMini:
            return 3.0 / 4.0
        case .none:
            return cameraManager.aspectRatio.portraitWidthToHeight
        }
    }

    private var pendingShutterBadge: String? {
        if cameraManager.pendingHalfFrameFirst != nil || cameraManager.pendingDoubleExposureFirst != nil {
            return "2/2"
        }
        return nil
    }

    private var hasActiveAccessory: Bool {
        cameraManager.lightLeakEnabled
            || cameraManager.doubleExposureEnabled
            || cameraManager.timerMode != .off
            || abs(cameraManager.exposureBias) >= 0.05
    }

    var body: some View {
        ZStack {
            // Pure OLED obsidian camera canvas
            Color(hex: 0x060607).ignoresSafeArea()

            VStack(spacing: 0) {
                // Ultra-clean 3-item top bar
                minimalTopBar
                    .padding(.horizontal, 18)
                    .padding(.top, 6)
                    .padding(.bottom, 10)

                // Spacious, distraction-free optical viewfinder
                viewfinderStage
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 12)

                // Collapsible Dazz Accessory Tray (hidden by default for Zen minimalism)
                if showAccessoryTray {
                    accessoryTray
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                // Single clean tactile bottom console
                minimalBottomDeck
                    .padding(.horizontal, 22)
                    .padding(.top, 18)
                    .padding(.bottom, 16)
            }

            // Whisper-quiet toast feedback
            if let toast = cameraManager.statusToast {
                VStack {
                    Text(toast)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color(hex: 0x161619).opacity(0.92))
                        .overlay(
                            Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                        )
                        .clipShape(Capsule())
                        .padding(.top, 56)
                    Spacer()
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .preferredColorScheme(.dark)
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

    // MARK: - Minimal Top Bar (3 Controls Only)

    private var minimalTopBar: some View {
        HStack {
            // Left: Flash
            Button {
                SoundHapticEngine.shared.playButtonTap()
                cameraManager.flashPreference = cameraManager.flashPreference.next
            } label: {
                Image(systemName: cameraManager.flashPreference.iconName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(
                        cameraManager.flashPreference == .off
                        ? Color.white.opacity(0.65)
                        : cameraManager.activeProfile.accentColor
                    )
                    .frame(width: 36, height: 36)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)

            Spacer()

            // Center: Sleek Active Camera Pill -> Opens 20-Camera Collection
            Button {
                SoundHapticEngine.shared.playDialTick()
                showCameraShelf = true
            } label: {
                HStack(spacing: 7) {
                    Circle()
                        .fill(cameraManager.activeProfile.accentColor)
                        .frame(width: 6, height: 6)

                    Text(cameraManager.activeProfile.code)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color.white.opacity(0.45))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(Color(hex: 0x151518))
                        .overlay(
                            Capsule().stroke(Color.white.opacity(0.1), lineWidth: 0.8)
                        )
                )
            }
            .buttonStyle(.plain)

            Spacer()

            // Right: Flip Camera
            Button {
                cameraManager.toggleCameraPosition()
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.white.opacity(0.75))
                    .frame(width: 36, height: 36)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Pure Optical Viewfinder

    private var viewfinderStage: some View {
        GeometryReader { geo in
            let fitted = fitSize(container: geo.size, widthToHeight: effectiveViewfinderRatio)

            ZStack {
                if cameraManager.authState == .denied {
                    permissionDeniedCard
                        .frame(width: fitted.width, height: fitted.height)
                } else {
                    ZStack {
                        // GPU Real-Time 3D LUT Film Preview
                        MetalCameraPreview(bridge: cameraManager.previewBridge) { tapPoint, viewSize in
                            guard viewSize.width > 0, viewSize.height > 0 else { return }
                            if showAccessoryTray {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    showAccessoryTray = false
                                }
                            }
                            let normalized = CGPoint(
                                x: max(0, min(1, tapPoint.x / viewSize.width)),
                                y: max(0, min(1, tapPoint.y / viewSize.height))
                            )
                            cameraManager.focusAndExpose(atNormalizedPoint: normalized)
                            showFocusReticle(at: tapPoint)
                        }

                        // Double Exposure ghost overlay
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

                        // Optional minimal Rule-of-Thirds grid (off by default)
                        if cameraManager.showGrid {
                            viewfinderGrid
                                .allowsHitTesting(false)
                        }

                        // Minimal conditional HUD (only active multi-shot badge, zoom pill, or date preview)
                        VStack {
                            HStack {
                                if let firstHalf = cameraManager.pendingHalfFrameFirst {
                                    pendingFramePill(image: firstHalf, title: "半格 1/2")
                                } else if let firstDbl = cameraManager.pendingDoubleExposureFirst {
                                    pendingFramePill(image: firstDbl, title: "重曝 1/2")
                                }
                                Spacer()
                            }
                            .padding(12)

                            Spacer()

                            ZStack {
                                // Subtle centered lens zoom pill (back camera only)
                                if !cameraManager.isUsingFrontCamera {
                                    HStack(spacing: 2) {
                                        if cameraManager.supportsUltraWide {
                                            zoomDot("0.5", factor: 0.5)
                                        }
                                        zoomDot("1×", factor: 1.0)
                                        zoomDot("2×", factor: 2.0)
                                    }
                                    .padding(3)
                                    .background(Color.black.opacity(0.42))
                                    .clipShape(Capsule())
                                }

                                // Subtle live quartz date preview on bottom-right
                                if let stamp = cameraManager.dateStamp.formattedText() {
                                    HStack {
                                        Spacer()
                                        Text(stamp)
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundColor(Color(hex: 0xFF7B33).opacity(0.88))
                                            .shadow(color: Color(hex: 0xFF2E00).opacity(0.8), radius: 4)
                                    }
                                    .allowsHitTesting(false)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.bottom, 10)
                        }

                        // Focus reticle
                        if let pt = focusReticlePoint {
                            FocusReticleView(
                                position: pt,
                                accentColor: cameraManager.activeProfile.accentColor
                            )
                        }

                        // Mechanical shutter curtain blackout
                        if cameraManager.shutterBlinkTrigger {
                            Color.black
                                .transition(.opacity)
                                .allowsHitTesting(false)
                        }

                        // Countdown numeral
                        if let sec = cameraManager.countdownRemaining {
                            Text("\(sec)")
                                .font(.system(size: 82, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.65), radius: 12)
                        }

                        // Subtle developing indicator
                        if cameraManager.isDeveloping {
                            ProgressView()
                                .tint(.white)
                                .padding(12)
                                .background(Color.black.opacity(0.6))
                                .clipShape(Circle())
                        }
                    }
                    .frame(width: fitted.width, height: fitted.height)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.white.opacity(0.11), lineWidth: 0.8)
                    )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func zoomDot(_ label: String, factor: CGFloat) -> some View {
        let isSelected = abs(cameraManager.currentDisplayZoom - factor) < 0.25
        return Button {
            cameraManager.setDisplayZoom(factor)
        } label: {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(isSelected ? cameraManager.activeProfile.accentColor : Color.white.opacity(0.75))
                .frame(width: 30, height: 22)
                .background(isSelected ? Color.white.opacity(0.14) : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Collapsible Accessory / FX Tray

    private var accessoryTray: some View {
        VStack(spacing: 12) {
            // Row 1: 6 sleek tactile switches
            HStack(spacing: 0) {
                accessoryItem(
                    icon: "aspectratio",
                    label: aspectLabel,
                    isActive: !cameraManager.activeProfile.locksAspectRatio
                ) {
                    if cameraManager.activeProfile.isHalfFrame {
                        cameraManager.showToast("HALF 35 固定為半格 2:3")
                    } else if cameraManager.activeProfile.isInstantFrame {
                        cameraManager.showToast("拍立得機型使用專屬相紙比例")
                    } else if cameraManager.activeProfile.isFisheye {
                        cameraManager.showToast("FISHEYE 魚眼固定為 1:1 圓形視角")
                    } else {
                        cameraManager.aspectRatio = cameraManager.aspectRatio.next
                    }
                }

                accessoryItem(
                    icon: "calendar",
                    label: cameraManager.dateStamp.shortBadge,
                    isActive: cameraManager.dateStamp != .off
                ) {
                    cameraManager.dateStamp = cameraManager.dateStamp.next
                }

                accessoryItem(
                    icon: "sun.max.fill",
                    label: "漏光",
                    isActive: cameraManager.lightLeakEnabled
                ) {
                    cameraManager.lightLeakEnabled.toggle()
                }

                accessoryItem(
                    icon: "square.on.square",
                    label: "重曝",
                    isActive: cameraManager.doubleExposureEnabled && !cameraManager.activeProfile.isHalfFrame
                ) {
                    if cameraManager.activeProfile.isHalfFrame {
                        cameraManager.showToast("半格機模式不支援同時雙重曝光")
                    } else {
                        cameraManager.doubleExposureEnabled.toggle()
                        if cameraManager.doubleExposureEnabled {
                            cameraManager.showToast("雙重曝光已開啟：拍兩張自動疊影")
                        }
                    }
                }

                accessoryItem(
                    icon: "timer",
                    label: cameraManager.timerMode.label,
                    isActive: cameraManager.timerMode != .off
                ) {
                    cameraManager.timerMode = cameraManager.timerMode.next
                }

                accessoryItem(
                    icon: "grid",
                    label: "格線",
                    isActive: cameraManager.showGrid
                ) {
                    cameraManager.showGrid.toggle()
                }
            }

            // Row 2: Clean EV Exposure Bias Slider
            HStack(spacing: 10) {
                Text("EV")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(Color.white.opacity(0.55))

                Slider(
                    value: Binding(
                        get: { Double(cameraManager.exposureBias) },
                        set: { cameraManager.setExposureBias(Float($0)) }
                    ),
                    in: -2.0...2.0,
                    step: 0.1
                )
                .tint(cameraManager.activeProfile.accentColor)

                Button {
                    SoundHapticEngine.shared.playButtonTap()
                    cameraManager.setExposureBias(0.0)
                } label: {
                    Text(String(format: "%+.1f", cameraManager.exposureBias))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(abs(cameraManager.exposureBias) < 0.05 ? Color.white.opacity(0.55) : cameraManager.activeProfile.accentColor)
                        .frame(width: 36, alignment: .trailing)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(hex: 0x141417))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white.opacity(0.1), lineWidth: 0.8)
                )
        )
    }

    private var aspectLabel: String {
        if cameraManager.activeProfile.isFisheye { return "1:1" }
        switch cameraManager.activeProfile.lutSpec.frameStyle {
        case .halfFrameDiptych: return "HALF"
        case .instantPolaroid, .instaxMini: return "INST"
        case .filmSprocket135: return "35MM"
        case .none: return cameraManager.aspectRatio.rawValue
        }
    }

    private func accessoryItem(
        icon: String,
        label: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            SoundHapticEngine.shared.playButtonTap()
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                Text(label)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
            }
            .foregroundColor(isActive ? cameraManager.activeProfile.accentColor : Color.white.opacity(0.45))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Single Clean Minimal Bottom Deck

    private var minimalBottomDeck: some View {
        HStack(alignment: .center) {
            // 1. Darkroom Gallery Thumbnail
            Button {
                SoundHapticEngine.shared.playButtonTap()
                showDarkroomGallery = true
            } label: {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: 0x17171B))
                    .frame(width: 44, height: 44)
                    .overlay {
                        if let thumb = photoStore.latestThumbnail {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else {
                            Image(systemName: "film")
                                .font(.system(size: 16))
                                .foregroundColor(Color.white.opacity(0.45))
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.2), lineWidth: 0.9)
                    )
            }
            .buttonStyle(.plain)

            Spacer()

            // 2. Import Photo Icon
            Button {
                SoundHapticEngine.shared.playButtonTap()
                showPhotoImport = true
            } label: {
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(Color.white.opacity(0.75))
                    .frame(width: 42, height: 42)
                    .background(Color(hex: 0x151518))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)

            Spacer()

            // 3. Minimalist Machined Shutter Button
            ShutterButton(
                accentColor: cameraManager.activeProfile.accentColor,
                isBusy: cameraManager.isCapturing || cameraManager.isDeveloping,
                isCountdownActive: cameraManager.countdownRemaining != nil,
                pendingStepBadge: pendingShutterBadge
            ) {
                cameraManager.triggerShutter()
            }

            Spacer()

            // 4. Accessories / FX Drawer Toggle
            Button {
                SoundHapticEngine.shared.playDialTick()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    showAccessoryTray.toggle()
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(showAccessoryTray ? .black : Color.white.opacity(0.8))
                        .frame(width: 42, height: 42)
                        .background(showAccessoryTray ? cameraManager.activeProfile.accentColor : Color(hex: 0x151518))
                        .clipShape(Circle())

                    if hasActiveAccessory && !showAccessoryTray {
                        Circle()
                            .fill(cameraManager.activeProfile.accentColor)
                            .frame(width: 7, height: 7)
                            .offset(x: -1, y: 1)
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer()

            // 5. Iconic Retro Camera Body Switcher (Opens 20-Camera Collection)
            Button {
                SoundHapticEngine.shared.playDialTick()
                showCameraShelf = true
            } label: {
                RetroCameraIllustration(profile: cameraManager.activeProfile, compact: true)
                    .frame(width: 54, height: 38)
                    .padding(4)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Helpers

    private func pendingFramePill(image: UIImage, title: String) -> some View {
        HStack(spacing: 7) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 22, height: 28)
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
        .background(Color.black.opacity(0.7))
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
            .stroke(Color.white.opacity(0.16), lineWidth: 0.6)
        }
    }

    private var permissionDeniedCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera")
                .font(.system(size: 36, weight: .light))
                .foregroundColor(cameraManager.activeProfile.accentColor)
            Text("需要相機權限才能拍攝")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
            Text("請前往設定開啟 LumaRoll 相機權限，或點擊左下圖示匯入相簿照片。")
                .font(.system(size: 12))
                .foregroundColor(Color.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("前往設定")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(cameraManager.activeProfile.accentColor)
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0x131316))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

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
