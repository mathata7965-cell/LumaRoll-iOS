import UIKit
import AVFoundation
import CoreImage
import Combine

enum CameraAuthState {
    case unknown
    case authorized
    case denied
}

final class CameraManager: NSObject, ObservableObject {
    // MARK: - Published UI State
    @Published var authState: CameraAuthState = .unknown
    @Published var isSessionRunning: Bool = false
    @Published var isUsingFrontCamera: Bool = false
    @Published var supportsUltraWide: Bool = false
    @Published var currentDisplayZoom: CGFloat = 1.0
    @Published var exposureBias: Float = 0.0
    @Published var isCapturing: Bool = false
    @Published var isDeveloping: Bool = false
    @Published var shutterBlinkTrigger: Bool = false
    @Published var countdownRemaining: Int? = nil

    // Camera settings
    @Published var activeProfile: CameraProfile = {
        if let saved = UserDefaults.standard.string(forKey: "lumaroll_last_camera") {
            return CameraProfile.profile(for: saved)
        }
        return CameraProfile.allCameras[0]
    }() {
        didSet {
            UserDefaults.standard.set(activeProfile.id, forKey: "lumaroll_last_camera")
            lightLeakStyle = activeProfile.lutSpec.defaultLightLeak ? .random : .off
            if !activeProfile.isHalfFrame {
                pendingHalfFrameFirst = nil
            }
            if activeProfile.isHalfFrame {
                doubleExposureEnabled = false
            }
            syncRenderSnapshot()
        }
    }

    @Published var favoriteCameraIds: Set<String> = {
        if let arr = UserDefaults.standard.stringArray(forKey: "lumaroll_favorite_cameras") {
            return Set(arr)
        }
        return ["cpm35", "classic_u", "gr_f", "fxn_r", "ccd_r", "fqs_r"]
    }() {
        didSet {
            UserDefaults.standard.set(Array(favoriteCameraIds), forKey: "lumaroll_favorite_cameras")
        }
    }

    @Published var aspectRatio: AspectRatioMode = .fourThree
    @Published var dateStamp: DateStampMode = .todayShort
    @Published var flashPreference: FlashPreference = .off
    @Published var timerMode: TimerMode = .off

    @Published var lightLeakStyle: LightLeakStyle = .off {
        didSet {
            let nextEnabled = (lightLeakStyle != .off)
            if lightLeakEnabled != nextEnabled {
                lightLeakEnabled = nextEnabled
            }
            syncRenderSnapshot()
        }
    }

    @Published var lightLeakEnabled: Bool = false {
        didSet {
            if lightLeakEnabled && lightLeakStyle == .off {
                lightLeakStyle = .random
            } else if !lightLeakEnabled && lightLeakStyle != .off {
                lightLeakStyle = .off
            }
            syncRenderSnapshot()
        }
    }

    @Published var lensAccessory: LensAccessory = .none {
        didSet { syncRenderSnapshot() }
    }
    @Published var flashGel: FlashColorGel = .none {
        didSet { syncRenderSnapshot() }
    }
    @Published var dustScratchesEnabled: Bool = false {
        didSet { syncRenderSnapshot() }
    }
    @Published var frameOverride: FrameOverrideMode = .cameraDefault
    @Published var whiteBalanceShift: Float = 0.0 {
        didSet { syncRenderSnapshot() }
    }

    @Published var doubleExposureEnabled: Bool = false {
        didSet {
            if !doubleExposureEnabled {
                pendingDoubleExposureFirst = nil
            }
        }
    }
    @Published var showGrid: Bool = false
    @Published var showHorizonLevel: Bool = false
    @Published var grainMultiplier: CGFloat = 1.0 {
        didSet { syncRenderSnapshot() }
    }
    @Published var soundEnabled: Bool = true {
        didSet {
            SoundHapticEngine.shared.soundEnabled = soundEnabled
        }
    }

    // Multi-shot states (Half-frame & Double exposure)
    @Published var pendingHalfFrameFirst: UIImage? = nil
    @Published var pendingDoubleExposureFirst: UIImage? = nil
    @Published var statusToast: String? = nil

    // Live Metal preview bridge
    let previewBridge = MetalPreviewBridge()

    // PhotoStore reference injected by view
    weak var photoStore: PhotoStore?

    // Computed framing helpers
    var effectiveFrameStyle: FilmFrameStyle {
        switch frameOverride {
        case .cameraDefault:
            return activeProfile.lutSpec.frameStyle
        case .none:
            return activeProfile.isHalfFrame ? .halfFrameDiptych : .none
        case .instantPolaroid:
            return .instantPolaroid
        case .instaxMini:
            return .instaxMini
        case .filmSprocket135:
            return .filmSprocket135
        case .cinemaAnamorphic:
            return .cinemaAnamorphic
        case .slideMount:
            return .slideMount
        }
    }

    var effectiveIsFisheye: Bool {
        activeProfile.isFisheye || lensAccessory == .fisheye
    }

    var locksAspectRatio: Bool {
        if effectiveIsFisheye { return true }
        switch effectiveFrameStyle {
        case .none:
            return false
        default:
            return true
        }
    }

    var activeAccessoryCount: Int {
        var count = 0
        if lensAccessory != .none { count += 1 }
        if flashGel != .none { count += 1 }
        if lightLeakStyle != .off { count += 1 }
        if dustScratchesEnabled { count += 1 }
        if frameOverride != .cameraDefault { count += 1 }
        return count
    }

    var activeAccessoryBadges: [String] {
        var badges: [String] = []
        if lensAccessory != .none { badges.append(lensAccessory.badge) }
        if flashGel != .none { badges.append("\(flashGel.badge) GEL") }
        if lightLeakStyle != .off { badges.append("LEAK") }
        if dustScratchesEnabled { badges.append("DUST") }
        if frameOverride != .cameraDefault { badges.append(frameOverride.badge) }
        return badges
    }

    func resetAccessories() {
        SoundHapticEngine.shared.playButtonTap()
        lensAccessory = .none
        flashGel = .none
        lightLeakStyle = activeProfile.lutSpec.defaultLightLeak ? .random : .off
        dustScratchesEnabled = false
        frameOverride = .cameraDefault
    }

    // MARK: - Private AVFoundation Properties
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.lumaroll.camera.session", qos: .userInitiated)
    private let videoDataQueue = DispatchQueue(label: "com.lumaroll.camera.videodata", qos: .userInteractive)
    private let photoOutput = AVCapturePhotoOutput()
    private let videoDataOutput = AVCaptureVideoDataOutput()

    private var currentVideoInput: AVCaptureDeviceInput?
    private var currentDevice: AVCaptureDevice?
    private var currentPosition: AVCaptureDevice.Position = .back
    private var wideBaseZoomFactor: CGFloat = 1.0
    private var pinchStartDisplayZoom: CGFloat = 1.0
    private var isConfigured = false
    private var countdownTimer: Timer?
    private var toastWorkItem: DispatchWorkItem?

    private let snapshotLock = NSLock()
    private var renderSnapshot = LiveRenderConfig(profile: CameraProfile.allCameras[0])

    override init() {
        super.init()
        syncRenderSnapshot()
    }

    // MARK: - Lifecycle & Permissions

    func checkPermissionsAndStart() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            DispatchQueue.main.async { self.authState = .authorized }
            configureAndStartSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.authState = granted ? .authorized : .denied
                }
                if granted {
                    self?.configureAndStartSession()
                }
            }
        case .denied, .restricted:
            DispatchQueue.main.async { self.authState = .denied }
        @unknown default:
            DispatchQueue.main.async { self.authState = .denied }
        }
    }

    func startSession() {
        guard authState == .authorized else { return }
        sessionQueue.async { [weak self] in
            guard let self = self, self.isConfigured, !self.session.isRunning else { return }
            self.session.startRunning()
            DispatchQueue.main.async { self.isSessionRunning = self.session.isRunning }
        }
    }

    func stopSession() {
        cancelCountdown()
        sessionQueue.async { [weak self] in
            guard let self = self, self.session.isRunning else { return }
            self.session.stopRunning()
            DispatchQueue.main.async { self.isSessionRunning = false }
        }
    }

    private func configureAndStartSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if !self.isConfigured {
                self.configureSession(position: .back)
                self.isConfigured = true
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
            DispatchQueue.main.async {
                self.isSessionRunning = self.session.isRunning
            }
        }
    }

    private func configureSession(position: AVCaptureDevice.Position) {
        session.beginConfiguration()
        session.sessionPreset = .photo

        if let existingInput = currentVideoInput {
            session.removeInput(existingInput)
            currentVideoInput = nil
        }

        guard let device = bestCameraDevice(for: position),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }

        session.addInput(input)
        currentVideoInput = input
        currentDevice = device
        currentPosition = position

        let (hasUltraWide, baseWide) = detectLensFactors(for: device, position: position)
        self.wideBaseZoomFactor = baseWide

        if position == .back {
            try? device.lockForConfiguration()
            device.videoZoomFactor = baseWide
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            device.unlockForConfiguration()
        }

        if !session.outputs.contains(videoDataOutput) {
            videoDataOutput.alwaysDiscardsLateVideoFrames = true
            videoDataOutput.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            videoDataOutput.setSampleBufferDelegate(self, queue: videoDataQueue)
            if session.canAddOutput(videoDataOutput) {
                session.addOutput(videoDataOutput)
            }
        }

        if !session.outputs.contains(photoOutput) {
            if session.canAddOutput(photoOutput) {
                session.addOutput(photoOutput)
            }
        }

        updateOutputConnections(position: position)
        session.commitConfiguration()

        DispatchQueue.main.async {
            self.isUsingFrontCamera = (position == .front)
            self.supportsUltraWide = hasUltraWide
            self.currentDisplayZoom = 1.0
            self.exposureBias = 0.0
        }
    }

    private func bestCameraDevice(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        if position == .front {
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        }
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [
                .builtInTripleCamera,
                .builtInDualWideCamera,
                .builtInDualCamera,
                .builtInWideAngleCamera
            ],
            mediaType: .video,
            position: .back
        )
        return discovery.devices.first
    }

    private func detectLensFactors(for device: AVCaptureDevice, position: AVCaptureDevice.Position) -> (Bool, CGFloat) {
        guard position == .back else { return (false, 1.0) }
        if device.deviceType == .builtInTripleCamera || device.deviceType == .builtInDualWideCamera {
            if let firstSwitch = device.virtualDeviceSwitchOverVideoZoomFactors.first {
                let factor = CGFloat(truncating: firstSwitch)
                if factor >= 1.8 {
                    return (true, factor)
                }
            }
        }
        return (false, 1.0)
    }

    private func updateOutputConnections(position: AVCaptureDevice.Position) {
        if let videoConn = videoDataOutput.connection(with: .video) {
            applyPortraitOrientation(to: videoConn)
            if videoConn.isVideoMirroringSupported {
                videoConn.isVideoMirrored = (position == .front)
            }
        }
        if let photoConn = photoOutput.connection(with: .video) {
            applyPortraitOrientation(to: photoConn)
            if photoConn.isVideoMirroringSupported {
                photoConn.isVideoMirrored = (position == .front)
            }
        }
    }

    private func applyPortraitOrientation(to connection: AVCaptureConnection) {
        if #available(iOS 17.0, *) {
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
        } else {
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
        }
    }

    // MARK: - Camera Controls

    func toggleCameraPosition() {
        SoundHapticEngine.shared.playDialTick()
        let nextPosition: AVCaptureDevice.Position = (currentPosition == .back) ? .front : .back
        sessionQueue.async { [weak self] in
            self?.configureSession(position: nextPosition)
        }
    }

    func toggleFavorite(cameraId: String) {
        SoundHapticEngine.shared.playButtonTap()
        if favoriteCameraIds.contains(cameraId) {
            favoriteCameraIds.remove(cameraId)
        } else {
            favoriteCameraIds.insert(cameraId)
        }
    }

    func handlePinchZoom(scale: CGFloat, isBegan: Bool) {
        guard !isUsingFrontCamera else { return }
        if isBegan {
            pinchStartDisplayZoom = currentDisplayZoom
        }
        let minDisplay: CGFloat = supportsUltraWide ? 0.5 : 1.0
        let targetDisplay = max(minDisplay, min(4.0, pinchStartDisplayZoom * scale))
        setDisplayZoom(targetDisplay, animated: false, silent: true)
    }

    func setDisplayZoom(_ displayFactor: CGFloat, animated: Bool = true, silent: Bool = false) {
        if !silent {
            SoundHapticEngine.shared.playDialTick()
        }
        sessionQueue.async { [weak self] in
            guard let self = self, let device = self.currentDevice else { return }
            let rawTarget: CGFloat
            if displayFactor < 0.9 && self.supportsUltraWide {
                let ratio = max(0.0, (displayFactor - 0.5) / 0.5)
                rawTarget = 1.0 + ratio * max(0.0, self.wideBaseZoomFactor - 1.0)
            } else {
                rawTarget = displayFactor * self.wideBaseZoomFactor
            }

            let minZoom = device.minAvailableVideoZoomFactor
            let maxZoom = min(device.activeFormat.videoMaxZoomFactor, self.wideBaseZoomFactor * 5.0)
            let clamped = max(minZoom, min(maxZoom, rawTarget))

            do {
                try device.lockForConfiguration()
                if animated {
                    device.ramp(toVideoZoomFactor: clamped, withRate: 12.0)
                } else {
                    device.videoZoomFactor = clamped
                }
                device.unlockForConfiguration()

                let effectiveDisplay: CGFloat
                if clamped < self.wideBaseZoomFactor && self.wideBaseZoomFactor > 1.01 {
                    let frac = (clamped - 1.0) / max(0.01, self.wideBaseZoomFactor - 1.0)
                    effectiveDisplay = max(0.5, 0.5 + frac * 0.5)
                } else {
                    effectiveDisplay = clamped / max(1.0, self.wideBaseZoomFactor)
                }
                DispatchQueue.main.async {
                    self.currentDisplayZoom = effectiveDisplay
                }
            } catch { }
        }
    }

    func focusAndExpose(atNormalizedPoint point: CGPoint) {
        SoundHapticEngine.shared.playButtonTap()
        sessionQueue.async { [weak self] in
            guard let self = self, let device = self.currentDevice else { return }
            let sensorPoint: CGPoint
            if self.currentPosition == .front {
                sensorPoint = CGPoint(x: point.y, y: point.x)
            } else {
                sensorPoint = CGPoint(x: point.y, y: 1.0 - point.x)
            }

            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = sensorPoint
                    if device.isFocusModeSupported(.autoFocus) {
                        device.focusMode = .autoFocus
                    }
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = sensorPoint
                    if device.isExposureModeSupported(.autoExpose) {
                        device.exposureMode = .autoExpose
                    }
                }
                device.isSubjectAreaChangeMonitoringEnabled = true
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func setExposureBias(_ bias: Float) {
        let clampedLocal = max(-2.0, min(2.0, bias))
        DispatchQueue.main.async {
            self.exposureBias = clampedLocal
        }
        sessionQueue.async { [weak self] in
            guard let self = self, let device = self.currentDevice else { return }
            let clamped = max(max(-2.0, device.minExposureTargetBias), min(min(2.0, device.maxExposureTargetBias), clampedLocal))
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(clamped, completionHandler: nil)
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func setWhiteBalanceShift(_ shift: Float) {
        whiteBalanceShift = max(-1.0, min(1.0, shift))
    }

    // MARK: - Shutter & Countdown Flow

    func triggerShutter() {
        guard !isCapturing && !isDeveloping else { return }
        if countdownRemaining != nil {
            cancelCountdown()
            return
        }

        if timerMode == .off {
            captureNow()
        } else {
            startCountdown(seconds: timerMode.rawValue)
        }
    }

    private func startCountdown(seconds: Int) {
        countdownRemaining = seconds
        SoundHapticEngine.shared.playCountdownTick()
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            guard let self = self else {
                timer.invalidate()
                return
            }
            if let current = self.countdownRemaining, current > 1 {
                self.countdownRemaining = current - 1
                SoundHapticEngine.shared.playCountdownTick()
            } else {
                timer.invalidate()
                self.countdownTimer = nil
                self.countdownRemaining = nil
                self.captureNow()
            }
        }
    }

    func cancelCountdown() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        DispatchQueue.main.async {
            self.countdownRemaining = nil
        }
    }

    func cancelPendingMultiShot() {
        SoundHapticEngine.shared.playButtonTap()
        pendingHalfFrameFirst = nil
        pendingDoubleExposureFirst = nil
        showToast("已清除第一張底片，可重新拍攝")
    }

    private func captureNow() {
        isCapturing = true
        SoundHapticEngine.shared.playShutter(style: activeProfile.shutterSoundStyle)

        shutterBlinkTrigger = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.shutterBlinkTrigger = false
        }

        let desiredFlash = flashPreference.avFlashMode
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            guard self.session.isRunning else {
                DispatchQueue.main.async { self.isCapturing = false }
                return
            }

            let settings = AVCapturePhotoSettings()
            if self.photoOutput.supportedFlashModes.contains(desiredFlash) {
                settings.flashMode = desiredFlash
            } else {
                settings.flashMode = .off
            }

            if let photoConn = self.photoOutput.connection(with: .video) {
                self.applyPortraitOrientation(to: photoConn)
                if photoConn.isVideoMirroringSupported {
                    photoConn.isVideoMirrored = (self.currentPosition == .front)
                }
            }

            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    func showToast(_ message: String) {
        toastWorkItem?.cancel()
        statusToast = message
        let item = DispatchWorkItem { [weak self] in
            self?.statusToast = nil
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: item)
    }

    private func syncRenderSnapshot() {
        snapshotLock.lock()
        renderSnapshot = LiveRenderConfig(
            profile: activeProfile,
            lensAccessory: lensAccessory,
            flashGel: flashGel,
            lightLeakStyle: lightLeakStyle,
            dustScratchesEnabled: dustScratchesEnabled,
            whiteBalanceShift: whiteBalanceShift,
            grainMultiplier: grainMultiplier,
            simulatedDirectFlash: false
        )
        snapshotLock.unlock()
    }
}

// MARK: - Live Video Data Output (Metal Viewfinder)

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let rawCI = CIImage(cvPixelBuffer: pixelBuffer)

        snapshotLock.lock()
        let config = renderSnapshot
        snapshotLock.unlock()

        let filtered = FilmColorEngine.shared.applyLivePreview(to: rawCI, config: config)
        previewBridge.pushFrame(filtered)
    }
}

// MARK: - Full-Resolution Still Photo Delegate

extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        guard error == nil,
              let data = photo.fileDataRepresentation(),
              let rawImage = UIImage(data: data) else {
            DispatchQueue.main.async {
                self.isCapturing = false
                self.showToast("快門拍攝失敗，請再試一次")
            }
            return
        }

        DispatchQueue.main.async {
            self.handleCapturedRawImage(rawImage)
        }
    }

    private func currentRenderOptions() -> FilmRenderOptions {
        FilmRenderOptions(
            profile: activeProfile,
            aspectRatio: aspectRatio,
            dateStamp: dateStamp,
            lightLeakEnabled: lightLeakEnabled,
            grainMultiplier: grainMultiplier,
            lensAccessory: lensAccessory,
            flashGel: flashGel,
            lightLeakStyle: lightLeakStyle,
            dustScratchesEnabled: dustScratchesEnabled,
            frameOverride: frameOverride,
            whiteBalanceShift: whiteBalanceShift,
            simulatedDirectFlash: flashPreference == .on
        )
    }

    private func handleCapturedRawImage(_ rawImage: UIImage) {
        let profile = activeProfile

        // Mode 1: Half-Frame 35mm (needs 2 consecutive shots)
        if profile.isHalfFrame {
            if let firstHalf = pendingHalfFrameFirst {
                pendingHalfFrameFirst = nil
                isCapturing = false
                isDeveloping = true
                let options = currentRenderOptions()
                Task { @MainActor in
                    let frameNo = self.photoStore?.nextFrameNumber() ?? 1
                    let developed = await Task.detached(priority: .userInitiated) {
                        FilmColorEngine.shared.developHalfFrame(
                            left: firstHalf,
                            right: rawImage,
                            options: options,
                            frameNumber: frameNo
                        )
                    }.value
                    _ = self.photoStore?.saveCapturedPhoto(
                        developedImage: developed,
                        originalImage: nil,
                        options: options,
                        isDoubleExposure: false,
                        isHalfFrame: true,
                        isImported: false,
                        frameNumber: frameNo
                    )
                    self.isDeveloping = false
                    SoundHapticEngine.shared.playSuccess()
                    self.showToast("半格底片 2/2 沖印完成")
                }
            } else {
                pendingHalfFrameFirst = rawImage.normalizedUpOrientation()
                isCapturing = false
                showToast("半格 1/2 已曝光，請拍攝第二張")
            }
            return
        }

        // Mode 2: Double Exposure (needs 2 consecutive shots)
        if doubleExposureEnabled {
            if let firstShot = pendingDoubleExposureFirst {
                pendingDoubleExposureFirst = nil
                isCapturing = false
                isDeveloping = true
                let options = currentRenderOptions()
                Task { @MainActor in
                    let frameNo = self.photoStore?.nextFrameNumber() ?? 1
                    let developed = await Task.detached(priority: .userInitiated) {
                        FilmColorEngine.shared.developDoubleExposure(
                            first: firstShot,
                            second: rawImage,
                            options: options,
                            frameNumber: frameNo
                        )
                    }.value
                    _ = self.photoStore?.saveCapturedPhoto(
                        developedImage: developed,
                        originalImage: nil,
                        options: options,
                        isDoubleExposure: true,
                        isHalfFrame: false,
                        isImported: false,
                        frameNumber: frameNo
                    )
                    self.isDeveloping = false
                    SoundHapticEngine.shared.playSuccess()
                    self.showToast("雙重曝光沖印完成")
                }
            } else {
                pendingDoubleExposureFirst = rawImage.normalizedUpOrientation()
                isCapturing = false
                showToast("重曝 1/2 已疊底，請拍攝第二張")
            }
            return
        }

        // Mode 3: Standard Single Film Shot
        isCapturing = false
        isDeveloping = true
        let options = currentRenderOptions()

        Task { @MainActor in
            let frameNo = self.photoStore?.nextFrameNumber() ?? 1
            let developed = await Task.detached(priority: .userInitiated) {
                FilmColorEngine.shared.developPhoto(rawImage, options: options, frameNumber: frameNo)
            }.value
            _ = self.photoStore?.saveCapturedPhoto(
                developedImage: developed,
                originalImage: rawImage,
                options: options,
                isDoubleExposure: false,
                isHalfFrame: false,
                isImported: false,
                frameNumber: frameNo
            )
            self.isDeveloping = false
            SoundHapticEngine.shared.playSuccess()
        }
    }
}
