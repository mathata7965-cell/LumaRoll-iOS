import UIKit
import Photos
import Combine

@MainActor
final class PhotoStore: ObservableObject {
    @Published private(set) var photos: [CapturedPhoto] = []
    @Published private(set) var totalFrameCounter: Int = 0
    @Published var autoSaveToPhotos: Bool {
        didSet {
            UserDefaults.standard.set(autoSaveToPhotos, forKey: "lumaroll_autosave_photos")
        }
    }

    private let fileManager = FileManager.default
    private let baseDirectory: URL
    private let indexURL: URL
    private let thumbnailCache = NSCache<NSString, UIImage>()

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.baseDirectory = docs.appendingPathComponent("LumaRollDarkroom", isDirectory: true)
        self.indexURL = baseDirectory.appendingPathComponent("darkroom_index.json")

        if UserDefaults.standard.object(forKey: "lumaroll_autosave_photos") == nil {
            self.autoSaveToPhotos = true
        } else {
            self.autoSaveToPhotos = UserDefaults.standard.bool(forKey: "lumaroll_autosave_photos")
        }

        self.totalFrameCounter = UserDefaults.standard.integer(forKey: "lumaroll_frame_counter")
        thumbnailCache.countLimit = 80

        ensureDirectoryExists()
        loadIndex()
    }

    var latestThumbnail: UIImage? {
        guard let first = photos.first else { return nil }
        return loadThumbnail(for: first, maxPixelSize: 220)
    }

    func nextFrameNumber() -> Int {
        totalFrameCounter += 1
        UserDefaults.standard.set(totalFrameCounter, forKey: "lumaroll_frame_counter")
        return totalFrameCounter
    }

    func saveCapturedPhoto(
        developedImage: UIImage,
        originalImage: UIImage?,
        options: FilmRenderOptions,
        isDoubleExposure: Bool = false,
        isHalfFrame: Bool = false,
        isImported: Bool = false,
        frameNumber: Int? = nil
    ) -> CapturedPhoto {
        let id = UUID()
        let number = frameNumber ?? nextFrameNumber()
        let developedName = "\(id.uuidString)_dev.jpg"
        let originalName: String? = originalImage != nil ? "\(id.uuidString)_raw.jpg" : nil

        let developedURL = baseDirectory.appendingPathComponent(developedName)
        if let devData = developedImage.jpegData(compressionQuality: 0.92) {
            try? devData.write(to: developedURL, options: .atomic)
        }

        if let orig = originalImage, let origName = originalName {
            let origURL = baseDirectory.appendingPathComponent(origName)
            let resizedOrig = orig.normalizedUpOrientation().resizedToMaxDimension(2200)
            if let rawData = resizedOrig.jpegData(compressionQuality: 0.88) {
                try? rawData.write(to: origURL, options: .atomic)
            }
        }

        let record = CapturedPhoto(
            id: id,
            createdAt: options.captureDate,
            cameraId: options.profile.id,
            cameraCode: options.profile.code,
            aspectRatioRaw: options.aspectRatio.rawValue,
            dateStampRaw: options.dateStamp.rawValue,
            hasLightLeak: options.effectiveLightLeakStyle != .off,
            isDoubleExposure: isDoubleExposure,
            isHalfFrame: isHalfFrame,
            isImported: isImported,
            developedFilename: developedName,
            originalFilename: originalName,
            frameNumber: number,
            lensAccessoryRaw: options.lensAccessory.rawValue,
            flashGelRaw: options.flashGel.rawValue,
            lightLeakStyleRaw: options.effectiveLightLeakStyle.rawValue,
            dustScratchesEnabled: options.dustScratchesEnabled,
            frameOverrideRaw: options.frameOverride.rawValue,
            whiteBalanceShift: options.whiteBalanceShift
        )

        photos.insert(record, at: 0)
        persistIndex()

        if autoSaveToPhotos {
            exportToSystemPhotoLibrary(developedImage) { _ in }
        }

        return record
    }

    func redevelopPhoto(_ photo: CapturedPhoto, options: FilmRenderOptions) -> CapturedPhoto? {
        guard let original = loadOriginalImage(for: photo) else { return nil }

        let newDeveloped = FilmColorEngine.shared.developPhoto(original, options: options, frameNumber: photo.frameNumber)
        let developedURL = baseDirectory.appendingPathComponent(photo.developedFilename)
        if let devData = newDeveloped.jpegData(compressionQuality: 0.92) {
            try? devData.write(to: developedURL, options: .atomic)
        }

        thumbnailCache.removeObject(forKey: photo.developedFilename as NSString)

        let updated = CapturedPhoto(
            id: photo.id,
            createdAt: photo.createdAt,
            cameraId: options.profile.id,
            cameraCode: options.profile.code,
            aspectRatioRaw: options.aspectRatio.rawValue,
            dateStampRaw: options.dateStamp.rawValue,
            hasLightLeak: options.effectiveLightLeakStyle != .off,
            isDoubleExposure: photo.isDoubleExposure,
            isHalfFrame: photo.isHalfFrame,
            isImported: photo.isImported,
            developedFilename: photo.developedFilename,
            originalFilename: photo.originalFilename,
            frameNumber: photo.frameNumber,
            lensAccessoryRaw: options.lensAccessory.rawValue,
            flashGelRaw: options.flashGel.rawValue,
            lightLeakStyleRaw: options.effectiveLightLeakStyle.rawValue,
            dustScratchesEnabled: options.dustScratchesEnabled,
            frameOverrideRaw: options.frameOverride.rawValue,
            whiteBalanceShift: options.whiteBalanceShift
        )

        if let idx = photos.firstIndex(where: { $0.id == photo.id }) {
            photos[idx] = updated
            persistIndex()
        }

        return updated
    }

    func redevelopPhoto(
        _ photo: CapturedPhoto,
        with profile: CameraProfile,
        dateStamp: DateStampMode,
        lightLeakEnabled: Bool
    ) -> CapturedPhoto? {
        let options = FilmRenderOptions(
            profile: profile,
            aspectRatio: photo.aspectRatio,
            dateStamp: dateStamp,
            lightLeakEnabled: lightLeakEnabled,
            lightLeakSeed: Int.random(in: 0...9999),
            grainMultiplier: 1.0,
            captureDate: photo.createdAt,
            lensAccessory: photo.lensAccessory,
            flashGel: photo.flashGel,
            lightLeakStyle: lightLeakEnabled ? .random : .off,
            dustScratchesEnabled: photo.hasDustScratches,
            frameOverride: photo.frameOverride,
            whiteBalanceShift: photo.wbShift
        )
        return redevelopPhoto(photo, options: options)
    }

    func deletePhoto(_ photo: CapturedPhoto) {
        let devURL = baseDirectory.appendingPathComponent(photo.developedFilename)
        try? fileManager.removeItem(at: devURL)

        if let origName = photo.originalFilename {
            let origURL = baseDirectory.appendingPathComponent(origName)
            try? fileManager.removeItem(at: origURL)
        }

        thumbnailCache.removeObject(forKey: photo.developedFilename as NSString)
        photos.removeAll(where: { $0.id == photo.id })
        persistIndex()
    }

    func loadDevelopedImage(for photo: CapturedPhoto) -> UIImage? {
        let url = baseDirectory.appendingPathComponent(photo.developedFilename)
        return UIImage(contentsOfFile: url.path)
    }

    func loadOriginalImage(for photo: CapturedPhoto) -> UIImage? {
        guard let origName = photo.originalFilename else { return nil }
        let url = baseDirectory.appendingPathComponent(origName)
        return UIImage(contentsOfFile: url.path)
    }

    func developedFileURL(for photo: CapturedPhoto) -> URL {
        baseDirectory.appendingPathComponent(photo.developedFilename)
    }

    func loadThumbnail(for photo: CapturedPhoto, maxPixelSize: CGFloat = 420) -> UIImage? {
        let cacheKey = photo.developedFilename as NSString
        if let cached = thumbnailCache.object(forKey: cacheKey) {
            return cached
        }
        let url = baseDirectory.appendingPathComponent(photo.developedFilename)
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        let thumb = image.resizedToMaxDimension(maxPixelSize)
        thumbnailCache.setObject(thumb, forKey: cacheKey)
        return thumb
    }

    func exportToSystemPhotoLibrary(_ image: UIImage, completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { success, _ in
                DispatchQueue.main.async {
                    completion(success)
                }
            }
        }
    }

    // MARK: - Persistence

    private func ensureDirectoryExists() {
        if !fileManager.fileExists(atPath: baseDirectory.path) {
            try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        }
    }

    private func loadIndex() {
        guard fileManager.fileExists(atPath: indexURL.path),
              let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([CapturedPhoto].self, from: data) else {
            return
        }
        self.photos = decoded.filter { item in
            fileManager.fileExists(atPath: baseDirectory.appendingPathComponent(item.developedFilename).path)
        }
    }

    private func persistIndex() {
        ensureDirectoryExists()
        if let data = try? JSONEncoder().encode(photos) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }
}
