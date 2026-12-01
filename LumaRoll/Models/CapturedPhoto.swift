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

    var aspectRatio: AspectRatioMode {
        AspectRatioMode(rawValue: aspectRatioRaw) ?? .fourThree
    }

    var dateStamp: DateStampMode {
        DateStampMode(rawValue: dateStampRaw) ?? .todayShort
    }

    var profile: CameraProfile {
        CameraProfile.profile(for: cameraId)
    }

    var formattedCreatedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd HH:mm"
        return formatter.string(from: createdAt)
    }
}
