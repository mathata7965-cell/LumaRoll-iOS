import Foundation

struct CapturedPhoto: Identifiable, Codable, Hashable {
    let id: UUID
    let createdAt: Date
    let cameraId: String
    let cameraCode: String
    let aspectRatioRaw: String
    let dateStampRaw: String
    let hasLightLeak: Bool
    let isDoubleExposure: Bool
    let isHalfFrame: Bool
    let isImported: Bool
    let developedFilename: String
    let originalFilename: String?
    let frameNumber: Int

    // Backward-compatible optional metadata for Dazz optical accessories
    let lensAccessoryRaw: String?
    let flashGelRaw: String?
    let lightLeakStyleRaw: String?
    let dustScratchesEnabled: Bool?
    let frameOverrideRaw: String?
    let whiteBalanceShift: Float?

    init(
        id: UUID,
        createdAt: Date,
        cameraId: String,
        cameraCode: String,
        aspectRatioRaw: String,
        dateStampRaw: String,
        hasLightLeak: Bool,
        isDoubleExposure: Bool,
        isHalfFrame: Bool,
        isImported: Bool,
        developedFilename: String,
        originalFilename: String?,
        frameNumber: Int,
        lensAccessoryRaw: String? = nil,
        flashGelRaw: String? = nil,
        lightLeakStyleRaw: String? = nil,
        dustScratchesEnabled: Bool? = nil,
        frameOverrideRaw: String? = nil,
        whiteBalanceShift: Float? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.cameraId = cameraId
        self.cameraCode = cameraCode
        self.aspectRatioRaw = aspectRatioRaw
        self.dateStampRaw = dateStampRaw
        self.hasLightLeak = hasLightLeak
        self.isDoubleExposure = isDoubleExposure
        self.isHalfFrame = isHalfFrame
        self.isImported = isImported
        self.developedFilename = developedFilename
        self.originalFilename = originalFilename
        self.frameNumber = frameNumber
        self.lensAccessoryRaw = lensAccessoryRaw
        self.flashGelRaw = flashGelRaw
        self.lightLeakStyleRaw = lightLeakStyleRaw
        self.dustScratchesEnabled = dustScratchesEnabled
        self.frameOverrideRaw = frameOverrideRaw
        self.whiteBalanceShift = whiteBalanceShift
    }

    var aspectRatio: AspectRatioMode {
        AspectRatioMode(rawValue: aspectRatioRaw) ?? .fourThree
    }

    var dateStamp: DateStampMode {
        DateStampMode(rawValue: dateStampRaw) ?? .todayShort
    }

    var profile: CameraProfile {
        CameraProfile.profile(for: cameraId)
    }

    var lensAccessory: LensAccessory {
        guard let raw = lensAccessoryRaw else { return .none }
        return LensAccessory(rawValue: raw) ?? .none
    }

    var flashGel: FlashColorGel {
        guard let raw = flashGelRaw else { return .none }
        return FlashColorGel(rawValue: raw) ?? .none
    }

    var lightLeakStyle: LightLeakStyle {
        if let raw = lightLeakStyleRaw, let style = LightLeakStyle(rawValue: raw) {
            return style
        }
        return hasLightLeak ? .random : .off
    }

    var hasDustScratches: Bool {
        dustScratchesEnabled ?? false
    }

    var frameOverride: FrameOverrideMode {
        guard let raw = frameOverrideRaw else { return .cameraDefault }
        return FrameOverrideMode(rawValue: raw) ?? .cameraDefault
    }

    var wbShift: Float {
        whiteBalanceShift ?? 0.0
    }

    var hasOpticalAccessoryBadge: Bool {
        lensAccessory != .none || flashGel != .none || hasDustScratches
    }

    var formattedCreatedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd HH:mm"
        return formatter.string(from: createdAt)
    }
}
