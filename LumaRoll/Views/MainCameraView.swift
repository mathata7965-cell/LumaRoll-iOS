import SwiftUI
import UIKit

enum ShelfInitialFocus {
    case cameras
    case accessories
}

struct MainCameraView: View {
    @StateObject private var cameraManager = CameraManager()
    @StateObject private var photoStore = PhotoStore()
    @Environment(\.scenePhase) private var scenePhase

    @State private var showCameraShelf = false
    @State private var shelfInitialFocus: ShelfInitialFocus = .cameras
    @State private var showQuickSettings = false
    @State private var showDarkroomGallery = false
    @State private var showPhotoImport = false
    @State private var focusReticlePoint: CGPoint? = nil
    @State private var focusHideTask: DispatchWorkItem? = nil

    private var effectiveViewfinderRatio: CGFloat {
        if cameraManager.effectiveIsFisheye {
            return 1.0
        }
        switch cameraManager.effectiveFrameStyle {
        case .halfFrameDiptych, .filmSprocket135, .slideMount:
            return 2.0 / 3.0
        case .instantPolaroid:
            return 4.0 / 4.6
        case .instaxMini:
            return 3.0 / 4.0
        case .cinemaAnamorphic:
            return 4.0 / 3.0 // Cinema gate mask renders 2.39:1 inside 4:3 frame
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

    private var nextExpNumber: Int {
        photoStore.totalFrameCounter + 1
    }

    var body: some View {
        ZStack {
            // Authentic pebbled camera-back leatherette + brushed anodized metal chassis
            DazzChassisBackground()

            VStack(spacing: 0) {
                // Top Anodized Camera Plate (Flash, Timer, Recessed LCD Status Window, Flip, Menu)
                topAnodizedPlate
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
                    .padding(.bottom, 8)

                // Center Recessed Optical Viewfinder
                viewfinderStage
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 10)

                // Mid Hardware Console (5 Engraved Mini-Switches + Knurled EV/WB Thumbwheel)
                midHardwareConsole
                    .padding(.horizontal, 14)
                    .padding(.top, 10)

                // Bottom Tactile Shutter Deck (Slide Tray, Machined Shutter, 3D Camera Dock)
                bottomShutterDeck
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 12)
            }

            // Whisper-quiet Dazz status toast
            if let toast = cameraManager.statusToast {
                VStack {
                    Text(toast)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color(hex: 0x151518).opacity(0.94))
                        .overlay(
                            Capsule().stroke(cameraManager.activeProfile.accentColor.opacity(0.45), lineWidth: 0.9)
                        )
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
                        .padding(.top, 60)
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
            CameraShelfView(
                cameraManager: cameraManager,
                photoStore: photoStore,
                initialFocus: shelfInitialFocus
            )
        }
        .sheet(isPresented: $showQuickSettings) {
            DazzQuickSettingsSheet(cameraManager: cameraManager, photoStore: photoStore)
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

    // MARK: - Top Anodized Camera Plate

    private var topAnodizedPlate: some View {
        HStack(spacing: 8) {
            // Left cluster: Flash + Timer
            HStack(spacing: 6) {
                // Flash button with gel-tinted indicator
                Button {
                    SoundHapticEngine.shared.playButtonTap()
                    cameraManager.flashPreference = cameraManager.flashPreference.next
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: cameraManager.flashPreference.iconName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(
                                cameraManager.flashPreference == .off
                                ? Color.white.opacity(0.62)
                                : Color(hex: 0xFF9F1C)
                            )
                            .frame(width: 34, height: 34)
                            .background(hardwareKeycapBackground(isActive: cameraManager.flashPreference != .off))

                        if cameraManager.flashGel != .none {
                            Circle()
                                .fill(Color(hex: cameraManager.flashGel.hex))
                                .frame(width: 7, height: 7)
                                .overlay(Circle().stroke(Color.black, lineWidth: 1))
                                .offset(x: -2, y: 2)
                        }
                    }
                }
                .buttonStyle(.plain)

                // Self-timer button
                Button {
                    SoundHapticEngine.shared.playButtonTap()
                    cameraManager.timerMode = cameraManager.timerMode.next
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "timer")
                            .font(.system(size: 12, weight: .semibold))
                        if cameraManager.timerMode != .off {
                            Text(cameraManager.timerMode.label)
                                .font(.system(size: 9.5, weight: .black, design: .monospaced))
                        }
                    }
                    .foregroundColor(
                        cameraManager.timerMode == .off
                        ? Color.white.opacity(0.60)
                        : cameraManager.activeProfile.accentColor
                    )
                    .padding(.horizontal, cameraManager.timerMode == .off ? 0 : 7)
                    .frame(minWidth: 34, minHeight: 34)
                    .background(hardwareKeycapBackground(isActive: cameraManager.timerMode != .off))
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 6)

            // Center: Recessed Vintage LCD Status Window
            Button {
                SoundHapticEngine.shared.playDialTick()
                shelfInitialFocus = .cameras
                showCameraShelf = true
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(cameraManager.activeProfile.accentColor)
                        .frame(width: 6, height: 6)
                        .shadow(color: cameraManager.activeProfile.accentColor.opacity(0.9), radius: 3)

                    Text(cameraManager.activeProfile.code)
                        .font(.system(size: 12, weight: .black, design: .monospaced))
                        .foregroundColor(Color(hex: 0xFFE3B3))
                        .lineLimit(1)

                    Rectangle()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 1, height: 11)

                    Text(String(format: "#%03d", nextExpNumber))
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(hex: 0xFF8C3B))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(hex: 0x070809))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.white.opacity(0.16), lineWidth: 0.9)
                        )
                        .shadow(color: .black.opacity(0.65), radius: 2, y: 1)
                )
            }
            .buttonStyle(.plain)

            Spacer(minLength: 6)

            // Right cluster: Flip Camera + More Settings
            HStack(spacing: 6) {
                Button {
                    cameraManager.toggleCameraPosition()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.76))
                        .frame(width: 34, height: 34)
                        .background(hardwareKeycapBackground(isActive: false))
                }
                .buttonStyle(.plain)

                Button {
                    SoundHapticEngine.shared.playButtonTap()
                    showQuickSettings = true
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundColor(
                                (cameraManager.showGrid || cameraManager.showHorizonLevel)
                                ? cameraManager.activeProfile.accentColor
                                : Color.white.opacity(0.76)
                            )
                            .frame(width: 34, height: 34)
                            .background(hardwareKeycapBackground(isActive: cameraManager.showGrid || cameraManager.showHorizonLevel))
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func hardwareKeycapBackground(isActive: Bool) -> some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color(hex: 0x1E1F24), Color(hex: 0x121316)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(
                        isActive ? cameraManager.activeProfile.accentColor.opacity(0.45) : Color.white.opacity(0.11),
                        lineWidth: 0.8
                    )
            )
    }

    // MARK: - Center Recessed Optical Viewfinder

    private var viewfinderStage: some View {
        GeometryReader { geo in
            let fitted = fitSize(container: geo.size, widthToHeight: effectiveViewfinderRatio)

            ZStack {
                if cameraManager.authState == .denied {
                    permissionDeniedCard
                        .frame(width: fitted.width, height: fitted.height)
                } else {
                    ZStack {
                        // GPU Real-Time 3D LUT + Optical Effects Viewfinder
                        MetalCameraPreview(
                            bridge: cameraManager.previewBridge,
                            onTapPoint: { tapPoint, viewSize in
                                guard viewSize.width > 0, viewSize.height > 0 else { return }
                                let normalized = CGPoint(
                                    x: max(0, min(1, tapPoint.x / viewSize.width)),
                                    y: max(0, min(1, tapPoint.y / viewSize.height))
                                )
                                cameraManager.focusAndExpose(atNormalizedPoint: normalized)
                                showFocusReticle(at: tapPoint)
                            },
                            onPinchZoom: { scale, isBegan in
                                cameraManager.handlePinchZoom(scale: scale, isBegan: isBegan)
                            }
                        )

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

                        // 2.39:1 Cinema Anamorphic Letterbox Gate Mask
                        if cameraManager.effectiveFrameStyle == .cinemaAnamorphic {
                            anamorphicCinemaMask(size: fitted)
                        }

                        // Rule-of-Thirds Grid
                        if cameraManager.showGrid {
                            viewfinderGrid
                                .allowsHitTesting(false)
                        }

                        // Optical Crosshair Horizon Level
                        if cameraManager.showHorizonLevel {
                            HorizonLevelView(accentColor: cameraManager.activeProfile.accentColor)
                        }

                        // Optical Viewfinder HUD (Multi-shot / Active Accessory Badges / Zoom / Date Stamp)
                        VStack {
                            HStack(alignment: .top) {
                                if let firstHalf = cameraManager.pendingHalfFrameFirst {
                                    pendingFramePill(image: firstHalf, title: "半格 1/2")
                                } else if let firstDbl = cameraManager.pendingDoubleExposureFirst {
                                    pendingFramePill(image: firstDbl, title: "重曝 1/2")
                                } else if !cameraManager.activeAccessoryBadges.isEmpty {
                                    Button {
                                        SoundHapticEngine.shared.playButtonTap()
                                        shelfInitialFocus = .accessories
                                        showCameraShelf = true
                                    } label: {
                                        HStack(spacing: 4) {
                                            ForEach(cameraManager.activeAccessoryBadges.prefix(3), id: \.self) { badge in
                                                Text(badge)
                                                    .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                                    .foregroundColor(Color(hex: 0xFFE3B3))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 3)
                                                    .background(Color.black.opacity(0.58))
                                                    .overlay(
                                                        Capsule().stroke(cameraManager.activeProfile.accentColor.opacity(0.5), lineWidth: 0.7)
                                                    )
                                                    .clipShape(Capsule())
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }

                                Spacer()

                                if cameraManager.effectiveFrameStyle != .none && cameraManager.effectiveFrameStyle != .cinemaAnamorphic {
                                    Text(frameTagText)
                                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                        .foregroundColor(Color.white.opacity(0.75))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Color.black.opacity(0.52))
                                        .clipShape(Capsule())
                                        .allowsHitTesting(false)
                                }
                            }
                            .padding(10)

                            Spacer()

                            ZStack {
                                // Centered optical focal length / zoom selector (back camera)
                                if !cameraManager.isUsingFrontCamera {
                                    HStack(spacing: 2) {
                                        if cameraManager.supportsUltraWide {
                                            zoomDot("0.5", factor: 0.5)
                                        }
                                        zoomDot("1×", factor: 1.0)
                                        zoomDot("2×", factor: 2.0)
                                    }
                                    .padding(3)
                                    .background(Color.black.opacity(0.55))
                                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.6))
                                    .clipShape(Capsule())
                                }

                                // Live quartz LED date preview
                                if let stamp = cameraManager.dateStamp.formattedText() {
                                    HStack {
                                        Spacer()
                                        Text(stamp)
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundColor(Color(hex: 0xFF7B33).opacity(0.90))
                                            .shadow(color: Color(hex: 0xFF2E00).opacity(0.85), radius: 4)
                                    }
                                    .allowsHitTesting(false)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.bottom, cameraManager.effectiveFrameStyle == .cinemaAnamorphic ? 24 : 9)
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

                        // Film developing indicator
                        if cameraManager.isDeveloping {
                            ProgressView()
                                .tint(.white)
                                .padding(12)
                                .background(Color.black.opacity(0.65))
                                .clipShape(Circle())
                        }
                    }
                    .frame(width: fitted.width, height: fitted.height)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        // Chamfered recessed viewfinder metallic bezel
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(Color.black, lineWidth: 2.2)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 0.9)
                            .padding(-1)
                    )
                    .shadow(color: .black.opacity(0.75), radius: 10, y: 4)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var frameTagText: String {
        switch cameraManager.effectiveFrameStyle {
        case .instantPolaroid: return "POLAROID"
        case .instaxMini: return "INSTAX"
        case .filmSprocket135: return "135 FILM"
        case .halfFrameDiptych: return "HALF 1/2"
        case .slideMount: return "SLIDE"
        case .cinemaAnamorphic: return "2.39:1"
        case .none: return ""
        }
    }

    private func anamorphicCinemaMask(size: CGSize) -> some View {
        let activeHeight = size.width / 2.39
        let barHeight = max(0, (size.height - activeHeight) * 0.5)
        return VStack(spacing: 0) {
            Color.black.opacity(0.92).frame(height: barHeight)
            Spacer()
            Color.black.opacity(0.92).frame(height: barHeight)
        }
        .allowsHitTesting(false)
    }

    private func zoomDot(_ label: String, factor: CGFloat) -> some View {
        let isSelected = abs(cameraManager.currentDisplayZoom - factor) < 0.25
        return Button {
            cameraManager.setDisplayZoom(factor)
        } label: {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(isSelected ? cameraManager.activeProfile.accentColor : Color.white.opacity(0.76))
                .frame(width: 30, height: 22)
                .background(isSelected ? Color.white.opacity(0.15) : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Mid Hardware Console (5 Engraved Switches + Knurled EV/WB Thumbwheel)

    private var midHardwareConsole: some View {
        VStack(spacing: 10) {
            // Row 1: 5 Physical Mini-Switches
            HStack(spacing: 8) {
                consoleMiniSwitch(
                    icon: "photo.on.rectangle",
                    label: "匯入",
                    isActive: false
                ) {
                    showPhotoImport = true
                }

                consoleMiniSwitch(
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

                consoleMiniSwitch(
                    icon: "calendar",
                    label: cameraManager.dateStamp.shortBadge,
                    isActive: cameraManager.dateStamp != .off
                ) {
                    cameraManager.dateStamp = cameraManager.dateStamp.next
                }

                consoleMiniSwitch(
                    icon: "aspectratio",
                    label: aspectLabel,
                    isActive: !cameraManager.locksAspectRatio
                ) {
                    if cameraManager.activeProfile.isHalfFrame {
                        cameraManager.showToast("HALF 35 固定為半格 2:3")
                    } else if cameraManager.effectiveIsFisheye {
                        cameraManager.showToast("魚眼鏡頭固定為 1:1 圓形視角")
                    } else if cameraManager.locksAspectRatio {
                        cameraManager.showToast("目前相紙/畫幅邊框已鎖定比例")
                    } else {
                        cameraManager.aspectRatio = cameraManager.aspectRatio.next
                    }
                }

                consoleMiniSwitch(
                    icon: "camera.filters",
                    label: cameraManager.activeAccessoryCount > 0 ? "配件·\(cameraManager.activeAccessoryCount)" : "配件",
                    isActive: cameraManager.activeAccessoryCount > 0
                ) {
                    shelfInitialFocus = .accessories
                    showCameraShelf = true
                }
            }

            // Row 2: Dazz Knurled Mechanical EV / WB Thumbwheel
            DazzMechanicalDial(
                exposureBias: Binding(
                    get: { cameraManager.exposureBias },
                    set: { cameraManager.setExposureBias($0) }
                ),
                whiteBalanceShift: Binding(
                    get: { cameraManager.whiteBalanceShift },
                    set: { cameraManager.setWhiteBalanceShift($0) }
                ),
                accentColor: cameraManager.activeProfile.accentColor,
                onEVChanged: { cameraManager.setExposureBias($0) },
                onWBChanged: { cameraManager.setWhiteBalanceShift($0) }
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x16171B), Color(hex: 0x0F1013)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.09), lineWidth: 0.8)
                )
        )
    }

    private var aspectLabel: String {
        if cameraManager.effectiveIsFisheye { return "1:1" }
        switch cameraManager.effectiveFrameStyle {
        case .halfFrameDiptych: return "HALF"
        case .instantPolaroid, .instaxMini: return "INST"
        case .filmSprocket135: return "35MM"
        case .cinemaAnamorphic: return "2.39"
        case .slideMount: return "SLIDE"
        case .none: return cameraManager.aspectRatio.rawValue
        }
    }

    private func consoleMiniSwitch(
        icon: String,
        label: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            SoundHapticEngine.shared.playButtonTap()
            action()
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: icon)
                        .font(.system(size: 13.5, weight: .semibold))
                        .frame(height: 16)

                    if isActive {
                        Circle()
                            .fill(cameraManager.activeProfile.accentColor)
                            .frame(width: 4.5, height: 4.5)
                            .offset(x: 6, y: -2)
                    }
                }
                Text(label)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .lineLimit(1)
            }
            .foregroundColor(isActive ? Color.white : Color.white.opacity(0.54))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isActive ? Color(hex: 0x222329) : Color(hex: 0x131418))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(
                                isActive ? cameraManager.activeProfile.accentColor.opacity(0.45) : Color.white.opacity(0.07),
                                lineWidth: 0.7
                            )
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Tactile Shutter Deck

    private var bottomShutterDeck: some View {
        HStack(alignment: .center) {
            // Left: Darkroom Film Roll Slide Tray
            Button {
                SoundHapticEngine.shared.playButtonTap()
                showDarkroomGallery = true
            } label: {
                VStack(spacing: 4) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color(hex: 0x18191D))
                            .frame(width: 48, height: 48)
                            .overlay {
                                if let thumb = photoStore.latestThumbnail {
                                    Image(uiImage: thumb)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 44, height: 44)
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                } else {
                                    Image(systemName: "film")
                                        .font(.system(size: 17))
                                        .foregroundColor(Color.white.opacity(0.45))
                                }
                            }
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
                            )
                    }

                    Text(photoStore.photos.isEmpty ? "DARKROOM" : "\(photoStore.photos.count) EXP")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.48))
                }
                .frame(width: 68)
            }
            .buttonStyle(.plain)

            Spacer()

            // Center: Dazz Machined Shutter Release
            ShutterButton(
                accentColor: cameraManager.activeProfile.accentColor,
                bodyStyle: cameraManager.activeProfile.bodyStyle,
                isBusy: cameraManager.isCapturing || cameraManager.isDeveloping,
                isCountdownActive: cameraManager.countdownRemaining != nil,
                pendingStepBadge: pendingShutterBadge
            ) {
                cameraManager.triggerShutter()
            }

            Spacer()

            // Right: Miniature 3D Retro Camera Body Switcher
            Button {
                SoundHapticEngine.shared.playDialTick()
                shelfInitialFocus = .cameras
                showCameraShelf = true
            } label: {
                VStack(spacing: 4) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(hex: 0x141519))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                            )
                            .frame(width: 64, height: 48)

                        RetroCameraIllustration(profile: cameraManager.activeProfile, compact: true)
                            .frame(width: 52, height: 36)
                    }

                    Text(cameraManager.activeProfile.code)
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundColor(cameraManager.activeProfile.accentColor)
                        .lineLimit(1)
                }
                .frame(width: 68)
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
        .background(Color.black.opacity(0.75))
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
            Image(systemName: "camera")
                .font(.system(size: 36, weight: .light))
                .foregroundColor(cameraManager.activeProfile.accentColor)
            Text("需要相機權限才能拍攝")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
            Text("請前往設定開啟 LumaRoll 相機權限，或點擊左下角圖示從相簿匯入照片。")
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
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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

// MARK: - Dazz Quick Viewfinder & Body Settings Sheet

private struct DazzQuickSettingsSheet: View {
    @ObservedObject var cameraManager: CameraManager
    @ObservedObject var photoStore: PhotoStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: 0x0A0A0D).ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        // Grain intensity selector
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("底片銀鹽顆粒感")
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

                        // Viewfinder & Body Switches
                        VStack(spacing: 0) {
                            settingToggle("構圖九宮格", subtitle: "觀景窗顯示三分輔助線", isOn: $cameraManager.showGrid)
                            Divider().background(Color.white.opacity(0.07)).padding(.leading, 14)
                            settingToggle("光學水平儀", subtitle: "觀景窗中央即時顯示水平準心", isOn: $cameraManager.showHorizonLevel)
                            Divider().background(Color.white.opacity(0.07)).padding(.leading, 14)
                            settingToggle("機械快門與撥盤音效", subtitle: "依機型播放機械快門、拍立得吐片或 CCD 音效", isOn: $cameraManager.soundEnabled)
                            Divider().background(Color.white.opacity(0.07)).padding(.leading, 14)
                            settingToggle("自動存入 iPhone 系統相簿", subtitle: "同時保留於 App 暗房底片捲", isOn: $photoStore.autoSaveToPhotos)
                        }
                        .background(Color(hex: 0x151519))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .padding(16)
                }
            }
            .navigationTitle("觀景窗與機身設定")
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
        .presentationDragIndicator(.visible)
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
