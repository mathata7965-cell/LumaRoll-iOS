import Foundation
import AVFoundation
import CoreGraphics

enum AspectRatioMode: String, CaseIterable, Identifiable, Codable {
    case fourThree = "4:3"
    case threeTwo = "3:2"
    case square = "1:1"
    case sixteenNine = "16:9"

    var id: String { rawValue }

    /// Width / Height in portrait orientation
    var portraitWidthToHeight: CGFloat {
        switch self {
        case .fourThree: return 3.0 / 4.0
        case .threeTwo: return 2.0 / 3.0
        case .square: return 1.0
        case .sixteenNine: return 9.0 / 16.0
        }
    }

    var next: AspectRatioMode {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .fourThree }
        return all[(idx + 1) % all.count]
    }
}

enum DateStampMode: String, CaseIterable, Identifiable, Codable {
    case todayShort = "今日 '26"
    case retro98 = "復古 '98"
    case retro91 = "復古 '91"
    case off = "關閉"

    var id: String { rawValue }

    var shortBadge: String {
        switch self {
        case .todayShort: return "'26"
        case .retro98: return "'98"
        case .retro91: return "'91"
        case .off: return "OFF"
        }
    }

    var next: DateStampMode {
        switch self {
        case .todayShort: return .retro98
        case .retro98: return .retro91
        case .retro91: return .off
        case .off: return .todayShort
        }
    }

    func formattedText(for date: Date = Date()) -> String? {
        let cal = Calendar.current
        let month = cal.component(.month, from: date)
        let day = cal.component(.day, from: date)
        switch self {
        case .todayShort:
            let year = cal.component(.year, from: date) % 100
            return String(format: "'%02d %02d %02d", year, month, day)
        case .retro98:
            return String(format: "'98 %02d %02d", month, day)
        case .retro91:
            return String(format: "'91 %02d %02d", month, day)
        case .off:
            return nil
        }
    }
}

enum TimerMode: Int, CaseIterable, Identifiable, Codable {
    case off = 0
    case threeSec = 3
    case tenSec = 10

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .off: return "OFF"
        case .threeSec: return "3s"
        case .tenSec: return "10s"
        }
    }

    var next: TimerMode {
        switch self {
        case .off: return .threeSec
        case .threeSec: return .tenSec
        case .tenSec: return .off
        }
    }
}

enum FlashPreference: String, CaseIterable, Identifiable, Codable {
    case off = "OFF"
    case on = "ON"
    case auto = "AUTO"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .off: return "bolt.slash.fill"
        case .on: return "bolt.fill"
        case .auto: return "bolt.badge.a.fill"
        }
    }

    var avFlashMode: AVCaptureDevice.FlashMode {
        switch self {
        case .off: return .off
        case .on: return .on
        case .auto: return .auto
        }
    }

    var next: FlashPreference {
        switch self {
        case .off: return .on
        case .on: return .auto
        case .auto: return .off
        }
    }
}

// MARK: - Dazz Optical Accessories & FX

enum LensAccessory: String, CaseIterable, Identifiable, Codable {
    case none = "原鏡"
    case star4 = "星芒 4×"
    case star6 = "星芒 6×"
    case prism = "稜鏡"
    case fisheye = "魚眼"
    case blackMist = "黑柔焦"
    case softFocus = "柔邊"

    var id: String { rawValue }

    var title: String { rawValue }

    var badge: String {
        switch self {
        case .none: return "STD"
        case .star4: return "STAR"
        case .star6: return "STAR6"
        case .prism: return "PRISM"
        case .fisheye: return "FISH"
        case .blackMist: return "MIST"
        case .softFocus: return "SOFT"
        }
    }

    var iconName: String {
        switch self {
        case .none: return "camera.aperture"
        case .star4: return "sparkles"
        case .star6: return "sparkle"
        case .prism: return "diamond.fill"
        case .fisheye: return "circle.dashed"
        case .blackMist: return "sun.haze.fill"
        case .softFocus: return "camera.filters"
        }
    }
}

enum FlashColorGel: String, CaseIterable, Identifiable, Codable {
    case none = "無"
    case amber = "暖橘"
    case pink = "霓虹粉"
    case violet = "迷幻紫"
    case cyan = "冰海藍"
    case emerald = "復古綠"

    var id: String { rawValue }

    var title: String { rawValue }

    var badge: String {
        switch self {
        case .none: return "OFF"
        case .amber: return "WARM"
        case .pink: return "PINK"
        case .violet: return "PURP"
        case .cyan: return "CYAN"
        case .emerald: return "GRN"
        }
    }

    var hex: UInt32 {
        switch self {
        case .none: return 0xFFFFFF
        case .amber: return 0xFF8C32
        case .pink: return 0xFF4D94
        case .violet: return 0x9B5CFF
        case .cyan: return 0x32D4FF
        case .emerald: return 0x36DF88
        }
    }
}

enum LightLeakStyle: String, CaseIterable, Identifiable, Codable {
    case off = "關"
    case random = "隨機"
    case warmEdge = "熾橘"
    case prismFlare = "彩虹"
    case vintageCorner = "紅暈"

    var id: String { rawValue }

    var title: String { rawValue }

    var badge: String {
        switch self {
        case .off: return "OFF"
        case .random: return "AUTO"
        case .warmEdge: return "EDGE"
        case .prismFlare: return "FLARE"
        case .vintageCorner: return "BURN"
        }
    }

    var next: LightLeakStyle {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .off }
        return all[(idx + 1) % all.count]
    }
}

enum FrameOverrideMode: String, CaseIterable, Identifiable, Codable {
    case cameraDefault = "依機型"
    case none = "無框"
    case instantPolaroid = "寶麗來"
    case instaxMini = "拍立得"
    case filmSprocket135 = "35mm"
    case cinemaAnamorphic = "寬銀幕"
    case slideMount = "幻燈片"

    var id: String { rawValue }

    var title: String { rawValue }

    var badge: String {
        switch self {
        case .cameraDefault: return "AUTO"
        case .none: return "FULL"
        case .instantPolaroid: return "POLA"
        case .instaxMini: return "MINI"
        case .filmSprocket135: return "35MM"
        case .cinemaAnamorphic: return "2.39"
        case .slideMount: return "SLIDE"
        }
    }
}

struct FilmRenderOptions {
    let profile: CameraProfile
    let aspectRatio: AspectRatioMode
    let dateStamp: DateStampMode
    let lightLeakEnabled: Bool
    let lightLeakSeed: Int
    let grainMultiplier: CGFloat
    let captureDate: Date
    let lensAccessory: LensAccessory
    let flashGel: FlashColorGel
    let lightLeakStyle: LightLeakStyle
    let dustScratchesEnabled: Bool
    let frameOverride: FrameOverrideMode
    let whiteBalanceShift: Float
    let simulatedDirectFlash: Bool

    var effectiveLightLeakStyle: LightLeakStyle {
        if lightLeakStyle != .off {
            return lightLeakStyle
        }
        return lightLeakEnabled ? .random : .off
    }

    var effectiveFrameStyle: FilmFrameStyle {
        switch frameOverride {
        case .cameraDefault:
            return profile.lutSpec.frameStyle
        case .none:
            return profile.isHalfFrame ? .halfFrameDiptych : .none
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
        profile.isFisheye || lensAccessory == .fisheye
    }

    init(
        profile: CameraProfile,
        aspectRatio: AspectRatioMode = .fourThree,
        dateStamp: DateStampMode = .todayShort,
        lightLeakEnabled: Bool = false,
        lightLeakSeed: Int = Int.random(in: 0...9999),
        grainMultiplier: CGFloat = 1.0,
        captureDate: Date = Date(),
        lensAccessory: LensAccessory = .none,
        flashGel: FlashColorGel = .none,
        lightLeakStyle: LightLeakStyle = .off,
        dustScratchesEnabled: Bool = false,
        frameOverride: FrameOverrideMode = .cameraDefault,
        whiteBalanceShift: Float = 0.0,
        simulatedDirectFlash: Bool = false
    ) {
        self.profile = profile
        self.aspectRatio = aspectRatio
        self.dateStamp = dateStamp
        self.lightLeakEnabled = lightLeakEnabled || lightLeakStyle != .off
        self.lightLeakSeed = lightLeakSeed
        self.grainMultiplier = grainMultiplier
        self.captureDate = captureDate
        self.lensAccessory = lensAccessory
        self.flashGel = flashGel
        self.lightLeakStyle = lightLeakStyle
        self.dustScratchesEnabled = dustScratchesEnabled
        self.frameOverride = frameOverride
        self.whiteBalanceShift = whiteBalanceShift
        self.simulatedDirectFlash = simulatedDirectFlash
    }
}
