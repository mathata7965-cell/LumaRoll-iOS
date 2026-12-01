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
    case off = "關閉"

    var id: String { rawValue }

    var shortBadge: String {
        switch self {
        case .todayShort: return "'26"
        case .retro98: return "'98"
        case .off: return "OFF"
        }
    }

    var next: DateStampMode {
        switch self {
        case .todayShort: return .retro98
        case .retro98: return .off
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

struct FilmRenderOptions {
    let profile: CameraProfile
    let aspectRatio: AspectRatioMode
    let dateStamp: DateStampMode
    let lightLeakEnabled: Bool
    let lightLeakSeed: Int
    let grainMultiplier: CGFloat
    let captureDate: Date

    init(
        profile: CameraProfile,
        aspectRatio: AspectRatioMode = .fourThree,
        dateStamp: DateStampMode = .todayShort,
        lightLeakEnabled: Bool = false,
        lightLeakSeed: Int = Int.random(in: 0...9999),
        grainMultiplier: CGFloat = 1.0,
        captureDate: Date = Date()
    ) {
        self.profile = profile
        self.aspectRatio = aspectRatio
        self.dateStamp = dateStamp
        self.lightLeakEnabled = lightLeakEnabled
        self.lightLeakSeed = lightLeakSeed
        self.grainMultiplier = grainMultiplier
        self.captureDate = captureDate
    }
}
