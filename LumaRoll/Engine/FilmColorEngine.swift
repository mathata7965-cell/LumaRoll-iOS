import UIKit
import CoreImage
import Metal

struct LiveRenderConfig {
    var profile: CameraProfile
    var lensAccessory: LensAccessory = .none
    var flashGel: FlashColorGel = .none
    var lightLeakStyle: LightLeakStyle = .off
    var dustScratchesEnabled: Bool = false
    var whiteBalanceShift: Float = 0.0
    var grainMultiplier: CGFloat = 1.0
    var simulatedDirectFlash: Bool = false
}

final class FilmColorEngine {
    static let shared = FilmColorEngine()

    let mtlDevice: MTLDevice?
    let ciContext: CIContext
    private let srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    private let dustLock = NSLock()
    private var dustOverlayCache: [Int: CIImage] = [:]

    private init() {
        let device = MTLCreateSystemDefaultDevice()
        self.mtlDevice = device
        if let device = device {
            self.ciContext = CIContext(
                mtlDevice: device,
                options: [
                    .workingColorSpace: CGColorSpaceCreateDeviceRGB(),
                    .cacheIntermediates: false
                ]
            )
        } else {
            self.ciContext = CIContext(options: [.cacheIntermediates: false])
        }
    }

    // MARK: - Live GPU Viewfinder Pipeline (60fps 3D LUT + Real-Time Optics)

    func applyLivePreview(to input: CIImage, config: LiveRenderConfig) -> CIImage {
        return applyCoreFilmPipeline(
            to: input,
            profile: config.profile,
            lensAccessory: config.lensAccessory,
            flashGel: config.flashGel,
            lightLeakStyle: config.lightLeakStyle,
            lightLeakSeed: 42,
            dustScratchesEnabled: config.dustScratchesEnabled,
            whiteBalanceShift: config.whiteBalanceShift,
            grainMultiplier: config.grainMultiplier,
            simulatedDirectFlash: config.simulatedDirectFlash,
            isLivePreview: true
        )
    }

    // MARK: - Single Photo Full-Resolution Development

    func developPhoto(_ rawImage: UIImage, options: FilmRenderOptions, frameNumber: Int = 1) -> UIImage {
        let normalized = rawImage.normalizedUpOrientation().resizedToMaxDimension(2400)
        let targetAspect = desiredAspectRatio(for: options)
        let preserveLandscape = !(options.profile.locksAspectRatio || options.effectiveIsFisheye)

        let cropped = normalized.croppedToAspect(
            targetWidthToHeight: targetAspect,
            preserveLandscape: preserveLandscape
        )
        guard let ciInput = CIImage(image: cropped) else { return cropped }

        let processedCI = applyCoreFilmPipeline(
            to: ciInput,
            profile: options.profile,
            lensAccessory: options.lensAccessory,
            flashGel: options.flashGel,
            lightLeakStyle: options.effectiveLightLeakStyle,
            lightLeakSeed: options.lightLeakSeed,
            dustScratchesEnabled: options.dustScratchesEnabled,
            whiteBalanceShift: options.whiteBalanceShift,
            grainMultiplier: options.grainMultiplier,
            simulatedDirectFlash: options.simulatedDirectFlash,
            isLivePreview: false
        )

        guard let cgOutput = ciContext.createCGImage(processedCI, from: ciInput.extent) else {
            return cropped
        }

        let developedCore = UIImage(cgImage: cgOutput, scale: 1.0, orientation: .up)
        return applyFinishingFrameAndStamp(
            to: developedCore,
            options: options,
            frameNumber: frameNumber
        )
    }

    // MARK: - Double Exposure Development

    func developDoubleExposure(
        first rawFirst: UIImage,
        second rawSecond: UIImage,
        options: FilmRenderOptions,
        frameNumber: Int = 1
    ) -> UIImage {
        let targetAspect = desiredAspectRatio(for: options)
        let preserveLandscape = !(options.profile.locksAspectRatio || options.effectiveIsFisheye)

        let firstCropped = rawFirst.normalizedUpOrientation()
            .resizedToMaxDimension(2200)
            .croppedToAspect(targetWidthToHeight: targetAspect, preserveLandscape: preserveLandscape)
        let secondCropped = rawSecond.normalizedUpOrientation()
            .resizedToMaxDimension(2200)
            .croppedToAspect(targetWidthToHeight: targetAspect, preserveLandscape: preserveLandscape)

        let canvasSize = firstCropped.size
        let secondMatched = secondCropped.resizedToExactSize(canvasSize)

        guard let ciFirst = CIImage(image: firstCropped),
              let ciSecond = CIImage(image: secondMatched) else {
            return developPhoto(rawSecond, options: options, frameNumber: frameNumber)
        }

        let exposedFirst = scaleRGB(ciFirst, factor: 0.78)
        let exposedSecond = scaleRGB(ciSecond, factor: 0.78)

        let blended: CIImage
        if let screen = CIFilter(name: "CIScreenBlendMode") {
            screen.setValue(exposedSecond, forKey: kCIInputImageKey)
            screen.setValue(exposedFirst, forKey: kCIInputBackgroundImageKey)
            blended = (screen.outputImage ?? ciSecond).cropped(to: ciFirst.extent)
        } else {
            blended = ciSecond
        }

        let processedCI = applyCoreFilmPipeline(
            to: blended,
            profile: options.profile,
            lensAccessory: options.lensAccessory,
            flashGel: options.flashGel,
            lightLeakStyle: options.effectiveLightLeakStyle,
            lightLeakSeed: options.lightLeakSeed,
            dustScratchesEnabled: options.dustScratchesEnabled,
            whiteBalanceShift: options.whiteBalanceShift,
            grainMultiplier: options.grainMultiplier,
            simulatedDirectFlash: options.simulatedDirectFlash,
            isLivePreview: false
        )

        guard let cgOutput = ciContext.createCGImage(processedCI, from: ciFirst.extent) else {
            return firstCropped
        }

        let developedCore = UIImage(cgImage: cgOutput, scale: 1.0, orientation: .up)
        return applyFinishingFrameAndStamp(
            to: developedCore,
            options: options,
            frameNumber: frameNumber
        )
    }

    // MARK: - Half-Frame 35mm Diptych Development

    func developHalfFrame(
        left rawLeft: UIImage,
        right rawRight: UIImage,
        options: FilmRenderOptions,
        frameNumber: Int
    ) -> UIImage {
        let halfAspect: CGFloat = 2.0 / 3.0
        let leftBase = rawLeft.normalizedUpOrientation()
            .resizedToMaxDimension(1600)
            .croppedToAspect(targetWidthToHeight: halfAspect, preserveLandscape: false)
        let rightBase = rawRight.normalizedUpOrientation()
            .resizedToMaxDimension(1600)
            .croppedToAspect(targetWidthToHeight: halfAspect, preserveLandscape: false)

        let frameW: CGFloat = 960
        let frameH: CGFloat = 1440
        let leftMatched = leftBase.resizedToExactSize(CGSize(width: frameW, height: frameH))
        let rightMatched = rightBase.resizedToExactSize(CGSize(width: frameW, height: frameH))

        let leftDeveloped = applyPipelineToUIImage(
            leftMatched,
            options: options,
            seedOffset: 0
        )
        let rightDeveloped = applyPipelineToUIImage(
            rightMatched,
            options: options,
            seedOffset: 37
        )

        let outerBorderX: CGFloat = 56
        let outerBorderY: CGFloat = 114
        let centerDivider: CGFloat = 26
        let canvasW = outerBorderX * 2 + frameW * 2 + centerDivider
        let canvasH = outerBorderY * 2 + frameH

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: canvasW, height: canvasH), format: format)

        var composite = renderer.image { ctx in
            let cgCtx = ctx.cgContext

            UIColor(red: 0.055, green: 0.055, blue: 0.062, alpha: 1.0).setFill()
            cgCtx.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))

            let leftRect = CGRect(x: outerBorderX, y: outerBorderY, width: frameW, height: frameH)
            let rightRect = CGRect(x: outerBorderX + frameW + centerDivider, y: outerBorderY, width: frameW, height: frameH)

            leftDeveloped.draw(in: leftRect)
            rightDeveloped.draw(in: rightRect)

            let rebateColor = UIColor(red: 0.96, green: 0.56, blue: 0.22, alpha: 0.84)
            let rebateFont = UIFont.monospacedSystemFont(ofSize: 28, weight: .bold)
            let rebateAttrs: [NSAttributedString.Key: Any] = [
                .font: rebateFont,
                .foregroundColor: rebateColor
            ]

            let numA = max(1, (frameNumber % 36) + 1)
            ("LUMA 400   HALF-FRAME" as NSString).draw(at: CGPoint(x: outerBorderX + 10, y: 38), withAttributes: rebateAttrs)
            (String(format: "◀ %02dA      %02d ▶", numA, numA) as NSString).draw(at: CGPoint(x: rightRect.minX + 10, y: 38), withAttributes: rebateAttrs)
            (String(format: "%02dA", numA) as NSString).draw(at: CGPoint(x: leftRect.midX - 30, y: canvasH - 72), withAttributes: rebateAttrs)
            ("DX 400-72   35MM" as NSString).draw(at: CGPoint(x: rightRect.maxX - 310, y: canvasH - 72), withAttributes: rebateAttrs)
        }

        if let stampText = options.dateStamp.formattedText(for: options.captureDate) {
            composite = renderQuartzDateStamp(onto: composite, text: stampText, rightInsetRatio: 0.045, bottomInsetRatio: 0.085)
        }

        return composite
    }

    // MARK: - Core GPU 3D LUT + Optical Film Pipeline

    private func desiredAspectRatio(for options: FilmRenderOptions) -> CGFloat {
        if options.effectiveIsFisheye { return 1.0 }
        switch options.effectiveFrameStyle {
        case .instantPolaroid: return 4.0 / 4.6
        case .instaxMini: return 3.0 / 4.0
        case .halfFrameDiptych, .filmSprocket135, .slideMount: return 2.0 / 3.0
        case .cinemaAnamorphic: return 2.39 / 1.0
        case .none: return options.aspectRatio.portraitWidthToHeight
        }
    }

    private func applyFinishingFrameAndStamp(
        to developed: UIImage,
        options: FilmRenderOptions,
        frameNumber: Int
    ) -> UIImage {
        switch options.effectiveFrameStyle {
        case .instantPolaroid:
            return renderInstantPolaroidFrame(
                around: developed,
                brandTitle: "\(options.profile.code)  •  LUMAROLL",
                dateStamp: options.dateStamp,
                date: options.captureDate
            )
        case .instaxMini:
            return renderInstaxMiniFrame(
                around: developed,
                dateStamp: options.dateStamp,
                date: options.captureDate
            )
        case .filmSprocket135:
            var framed = developed
            if let stamp = options.dateStamp.formattedText(for: options.captureDate) {
                framed = renderQuartzDateStamp(onto: framed, text: stamp)
            }
            return render35mmSprocketFrame(around: framed, frameNumber: frameNumber)
        case .cinemaAnamorphic:
            var stamped = developed
            if let stamp = options.dateStamp.formattedText(for: options.captureDate) {
                stamped = renderQuartzDateStamp(onto: stamped, text: stamp, rightInsetRatio: 0.04, bottomInsetRatio: 0.06)
            }
            return renderCinemaAnamorphicFrame(around: stamped, code: options.profile.code, frameNumber: frameNumber)
        case .slideMount:
            return renderSlideMountFrame(
                around: developed,
                code: options.profile.code,
                dateStamp: options.dateStamp,
                date: options.captureDate,
                frameNumber: frameNumber
            )
        case .none, .halfFrameDiptych:
            if let stampText = options.dateStamp.formattedText(for: options.captureDate) {
                return renderQuartzDateStamp(onto: developed, text: stampText)
            }
            return developed
        }
    }

    private func applyPipelineToUIImage(
        _ image: UIImage,
        options: FilmRenderOptions,
        seedOffset: Int
    ) -> UIImage {
        guard let ciInput = CIImage(image: image) else { return image }
        let processed = applyCoreFilmPipeline(
            to: ciInput,
            profile: options.profile,
            lensAccessory: options.lensAccessory,
            flashGel: options.flashGel,
            lightLeakStyle: options.effectiveLightLeakStyle,
            lightLeakSeed: options.lightLeakSeed + seedOffset,
            dustScratchesEnabled: options.dustScratchesEnabled,
            whiteBalanceShift: options.whiteBalanceShift,
            grainMultiplier: options.grainMultiplier,
            simulatedDirectFlash: options.simulatedDirectFlash,
            isLivePreview: false
        )
        guard let cgOut = ciContext.createCGImage(processed, from: ciInput.extent) else {
            return image
        }
        return UIImage(cgImage: cgOut, scale: 1.0, orientation: .up)
    }

    private func applyCoreFilmPipeline(
        to input: CIImage,
        profile: CameraProfile,
        lensAccessory: LensAccessory,
        flashGel: FlashColorGel,
        lightLeakStyle: LightLeakStyle,
        lightLeakSeed: Int,
        dustScratchesEnabled: Bool,
        whiteBalanceShift: Float,
        grainMultiplier: CGFloat,
        simulatedDirectFlash: Bool,
        isLivePreview: Bool
    ) -> CIImage {
        let extent = input.extent
        guard extent.width > 1 && extent.height > 1 else { return input }

        let spec = profile.lutSpec
        var current = input
        let effectiveFisheye = spec.isFisheye || lensAccessory == .fisheye

        // 1. Real-Time Optical Fisheye Lens Distortion
        if effectiveFisheye {
            current = applyFisheyeOptics(to: current, extent: extent)
        }

        // 2. White Balance Temperature Shift (Dazz Mechanical WB Wheel)
        if abs(whiteBalanceShift) > 0.02 {
            current = applyWhiteBalance(to: current, extent: extent, shift: whiteBalanceShift)
        }

        // 3. Direct Vintage Flash Center Pop & Falloff (on Flash-ON still capture)
        if simulatedDirectFlash && !isLivePreview {
            current = applyDirectFlashLook(to: current, extent: extent)
        }

        // 4. GPU 32x32x32 3D Color Lookup Table (Core Film Emulsion Color Science)
        if let lutFilter = CIFilter(name: "CIColorCubeWithColorSpace") {
            let cubeData = FilmLUTGenerator.shared.cubeData(for: profile)
            lutFilter.setValue(current, forKey: kCIInputImageKey)
            lutFilter.setValue(FilmLUTGenerator.cubeDimension, forKey: "inputCubeDimension")
            lutFilter.setValue(cubeData, forKey: "inputCubeData")
            lutFilter.setValue(srgbColorSpace, forKey: "inputColorSpace")
            if let out = lutFilter.outputImage {
                current = out.cropped(to: extent)
            }
        }

        // 5. Optical Chromatic Aberration (full-res & fisheye)
        let caStrength = effectiveFisheye ? max(spec.chromaticAberration, 0.72) : spec.chromaticAberration
        if caStrength > 0.08 && (!isLivePreview || effectiveFisheye) {
            current = applyChromaticAberration(
                to: current,
                extent: extent,
                strength: caStrength * (isLivePreview ? 0.65 : 1.0)
            )
        }

        // 6. Optical Prism Split-Ghost Lens
        if lensAccessory == .prism {
            current = applyPrismLens(to: current, extent: extent, isLivePreview: isLivePreview)
        }

        // 7. Soft Focus Edge Diffusion
        if lensAccessory == .softFocus {
            current = applySoftFocusLens(to: current, extent: extent, isLivePreview: isLivePreview)
        }

        // 8. Black-Mist Soft Highlight Bloom (boosted when .blackMist is mounted)
        let effectiveBloom = lensAccessory == .blackMist ? max(0.55, spec.bloomAmount + 0.34) : spec.bloomAmount
        if effectiveBloom > 0.02, let bloom = CIFilter(name: "CIBloom") {
            let radiusScale: CGFloat = lensAccessory == .blackMist ? 0.024 : 0.018
            let radius = max(5.0, min(extent.width, extent.height) * (isLivePreview ? radiusScale * 0.78 : radiusScale))
            bloom.setValue(current, forKey: kCIInputImageKey)
            bloom.setValue(radius, forKey: kCIInputRadiusKey)
            bloom.setValue(effectiveBloom * (isLivePreview ? 0.80 : 1.0), forKey: kCIInputIntensityKey)
            if let out = bloom.outputImage {
                current = out.cropped(to: extent)
            }
        }

        // 9. Specular Starburst Cross-Screen Filter (4-point / 6-point)
        if lensAccessory == .star4 || lensAccessory == .star6 {
            current = applyStarburstFilter(
                to: current,
                extent: extent,
                points: lensAccessory == .star6 ? 6 : 4,
                isLivePreview: isLivePreview
            )
        }

        // 10. Two-Stage Physical Cinema Red-Orange Halation (800T / NTC 16 / KINO 239 / BlackMist)
        let effectiveHalation = lensAccessory == .blackMist ? max(spec.halationAmount, 0.28) : spec.halationAmount
        if effectiveHalation > 0.05 && !spec.isMonochrome {
            current = applyHalation(
                to: current,
                extent: extent,
                amount: effectiveHalation * (isLivePreview ? 0.78 : 1.0),
                isLivePreview: isLivePreview
            )
        }

        // 11. Flash Color Gel Overlay
        if flashGel != .none {
            current = applyFlashColorGel(
                to: current,
                extent: extent,
                gel: flashGel,
                intensity: isLivePreview ? 0.56 : 0.68
            )
        }

        // 12. Clumped Organic Silver-Halide Film Grain
        let effectiveGrain = min(0.45, spec.grainAmount * grainMultiplier)
        if effectiveGrain > 0.01 {
            current = applyOrganicFilmGrain(
                to: current,
                extent: extent,
                amount: isLivePreview ? effectiveGrain * 0.68 : effectiveGrain,
                grainSize: spec.grainSize,
                isLivePreview: isLivePreview
            )
        }

        // 13. Optical Lens Vignette (+ circular fisheye barrel falloff)
        let vigIntensity = effectiveFisheye ? max(spec.vignetteIntensity, 1.55) : spec.vignetteIntensity
        let vigRadius = effectiveFisheye ? min(spec.vignetteRadius, 1.12) : spec.vignetteRadius
        if vigIntensity > 0.01, let vignette = CIFilter(name: "CIVignette") {
            vignette.setValue(current, forKey: kCIInputImageKey)
            vignette.setValue(vigIntensity, forKey: kCIInputIntensityKey)
            vignette.setValue(vigRadius, forKey: kCIInputRadiusKey)
            if let out = vignette.outputImage {
                current = out.cropped(to: extent)
            }
        }

        if effectiveFisheye {
            current = applyFisheyeCircularMask(to: current, extent: extent)
        }

        // 14. Multi-Style Procedural Organic Film Light Leak
        if lightLeakStyle != .off {
            current = applyLightLeak(
                to: current,
                extent: extent,
                style: lightLeakStyle,
                seed: lightLeakSeed,
                intensity: isLivePreview ? 0.48 : 0.80
            )
        }

        // 15. Celluloid Dust & Micro-Scratches
        if dustScratchesEnabled {
            current = applyDustAndScratches(
                to: current,
                extent: extent,
                seed: lightLeakSeed,
                alpha: isLivePreview ? 0.26 : 0.38
            )
        }

        return current.cropped(to: extent)
    }

    // MARK: - Optical & Lighting Effects

    private func applyWhiteBalance(to image: CIImage, extent: CGRect, shift: Float) -> CIImage {
        guard let filter = CIFilter(name: "CITemperatureAndTint") else { return image }
        // Positive shift = warmer amber (higher source neutral mapped to 6500K); negative = cooler blue
        let neutralTemp = 6500.0 + CGFloat(shift) * 2400.0
        let neutralTint = CGFloat(shift) * 6.0
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(x: neutralTemp, y: neutralTint), forKey: "inputNeutral")
        filter.setValue(CIVector(x: 6500, y: 0), forKey: "inputTargetNeutral")
        return (filter.outputImage ?? image).cropped(to: extent)
    }

    private func applyDirectFlashLook(to image: CIImage, extent: CGRect) -> CIImage {
        let shortEdge = min(extent.width, extent.height)
        guard let radial = CIFilter(name: "CIRadialGradient"),
              let softLight = CIFilter(name: "CISoftLightBlendMode") else {
            return image
        }
        radial.setValue(CIVector(x: extent.midX, y: extent.midY + extent.height * 0.04), forKey: "inputCenter")
        radial.setValue(shortEdge * 0.18, forKey: "inputRadius0")
        radial.setValue(shortEdge * 0.85, forKey: "inputRadius1")
        radial.setValue(CIColor(red: 0.82, green: 0.81, blue: 0.78, alpha: 0.42), forKey: "inputColor0")
        radial.setValue(CIColor(red: 0.16, green: 0.16, blue: 0.19, alpha: 0.48), forKey: "inputColor1")

        guard let grad = radial.outputImage?.cropped(to: extent) else { return image }
        softLight.setValue(grad, forKey: kCIInputImageKey)
        softLight.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (softLight.outputImage ?? image).cropped(to: extent)
    }

    private func applyFisheyeOptics(to image: CIImage, extent: CGRect) -> CIImage {
        guard let bump = CIFilter(name: "CIBumpDistortion") else { return image }
        let radius = min(extent.width, extent.height) * 0.70
        bump.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
        bump.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: kCIInputCenterKey)
        bump.setValue(radius, forKey: kCIInputRadiusKey)
        bump.setValue(0.66, forKey: kCIInputScaleKey)
        return (bump.outputImage ?? image).cropped(to: extent)
    }

    private func applyFisheyeCircularMask(to image: CIImage, extent: CGRect) -> CIImage {
        guard let radial = CIFilter(name: "CIRadialGradient"),
              let multiply = CIFilter(name: "CIMultiplyCompositing") else {
            return image
        }
        let shortEdge = min(extent.width, extent.height)
        radial.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: "inputCenter")
        radial.setValue(shortEdge * 0.42, forKey: "inputRadius0")
        radial.setValue(shortEdge * 0.58, forKey: "inputRadius1")
        radial.setValue(CIColor(red: 1, green: 1, blue: 1, alpha: 1), forKey: "inputColor0")
        radial.setValue(CIColor(red: 0.02, green: 0.02, blue: 0.025, alpha: 1), forKey: "inputColor1")

        guard let mask = radial.outputImage?.cropped(to: extent) else { return image }
        multiply.setValue(mask, forKey: kCIInputImageKey)
        multiply.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (multiply.outputImage ?? image).cropped(to: extent)
    }

    private func applyChromaticAberration(to image: CIImage, extent: CGRect, strength: CGFloat) -> CIImage {
        let shiftScale: CGFloat = 0.0045 * strength
        let cx = extent.midX
        let cy = extent.midY

        func scaleAroundCenter(_ img: CIImage, scale: CGFloat) -> CIImage {
            let t = CGAffineTransform(translationX: -cx, y: -cy)
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: cx, y: cy))
            return img.clampedToExtent().transformed(by: t).cropped(to: extent)
        }

        func isolateChannel(_ img: CIImage, r: CGFloat, g: CGFloat, b: CGFloat) -> CIImage? {
            guard let m = CIFilter(name: "CIColorMatrix") else { return nil }
            m.setValue(img, forKey: kCIInputImageKey)
            m.setValue(CIVector(x: r, y: 0, z: 0, w: 0), forKey: "inputRVector")
            m.setValue(CIVector(x: 0, y: g, z: 0, w: 0), forKey: "inputGVector")
            m.setValue(CIVector(x: 0, y: 0, z: b, w: 0), forKey: "inputBVector")
            m.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
            m.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBiasVector")
            return m.outputImage
        }

        let redShifted = scaleAroundCenter(image, scale: 1.0 + shiftScale)
        let blueShifted = scaleAroundCenter(image, scale: 1.0 - shiftScale)

        guard let rOnly = isolateChannel(redShifted, r: 1, g: 0, b: 0),
              let gOnly = isolateChannel(image, r: 0, g: 1, b: 0),
              let bOnly = isolateChannel(blueShifted, r: 0, g: 0, b: 1),
              let addRG = CIFilter(name: "CIAdditionCompositing"),
              let addRGB = CIFilter(name: "CIAdditionCompositing") else {
            return image
        }

        addRG.setValue(rOnly, forKey: kCIInputImageKey)
        addRG.setValue(gOnly, forKey: kCIInputBackgroundImageKey)
        guard let rg = addRG.outputImage else { return image }

        addRGB.setValue(bOnly, forKey: kCIInputImageKey)
        addRGB.setValue(rg, forKey: kCIInputBackgroundImageKey)
        return (addRGB.outputImage ?? image).cropped(to: extent)
    }

    private func applyStarburstFilter(to image: CIImage, extent: CGRect, points: Int, isLivePreview: Bool) -> CIImage {
        guard let threshold = CIFilter(name: "CIColorMatrix"),
              let clamp = CIFilter(name: "CIColorClamp"),
              let screen = CIFilter(name: "CIScreenBlendMode") else {
            return image
        }

        // Extract bright specular highlights (> 0.78)
        let gain: CGFloat = 4.6
        let bias: CGFloat = -0.78 * gain
        threshold.setValue(image, forKey: kCIInputImageKey)
        threshold.setValue(CIVector(x: gain, y: 0, z: 0, w: 0), forKey: "inputRVector")
        threshold.setValue(CIVector(x: 0, y: gain * 0.94, z: 0, w: 0), forKey: "inputGVector")
        threshold.setValue(CIVector(x: 0, y: 0, z: gain * 0.85, w: 0), forKey: "inputBVector")
        threshold.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        threshold.setValue(CIVector(x: bias, y: bias, z: bias, w: 0), forKey: "inputBiasVector")
        guard let hot = threshold.outputImage else { return image }

        clamp.setValue(hot, forKey: kCIInputImageKey)
        clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
        clamp.setValue(CIVector(x: 1.0, y: 0.95, z: 0.85, w: 1), forKey: "inputMaxComponents")
        guard let specular = clamp.outputImage?.cropped(to: extent) else { return image }

        let shortEdge = min(extent.width, extent.height)
        let spikeLength = max(14.0, shortEdge * (isLivePreview ? 0.034 : 0.048))
        let angles: [CGFloat] = points == 6
            ? [0.0, .pi / 3.0, -.pi / 3.0]
            : [.pi / 4.0, -.pi / 4.0]

        var combinedSpikes: CIImage? = nil
        for angle in angles {
            guard let blur = CIFilter(name: "CIMotionBlur") else { continue }
            blur.setValue(specular.clampedToExtent(), forKey: kCIInputImageKey)
            blur.setValue(spikeLength, forKey: kCIInputRadiusKey)
            blur.setValue(angle, forKey: kCIInputAngleKey)
            guard let streak = blur.outputImage?.cropped(to: extent) else { continue }
            if let existing = combinedSpikes, let add = CIFilter(name: "CIAdditionCompositing") {
                add.setValue(streak, forKey: kCIInputImageKey)
                add.setValue(existing, forKey: kCIInputBackgroundImageKey)
                combinedSpikes = (add.outputImage ?? existing).cropped(to: extent)
            } else {
                combinedSpikes = streak
            }
        }

        guard let rawStar = combinedSpikes else { return image }
        let boosted = scaleRGB(rawStar, factor: isLivePreview ? 1.05 : 1.25)

        screen.setValue(boosted, forKey: kCIInputImageKey)
        screen.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (screen.outputImage ?? image).cropped(to: extent)
    }

    private func applyPrismLens(to image: CIImage, extent: CGRect, isLivePreview: Bool) -> CIImage {
        let dx = extent.width * 0.058
        let dy = extent.height * 0.028

        func shiftedTinted(_ src: CIImage, tx: CGFloat, ty: CGFloat, r: CGFloat, g: CGFloat, b: CGFloat) -> CIImage? {
            let shifted = src.clampedToExtent()
                .transformed(by: CGAffineTransform(translationX: tx, y: ty))
                .cropped(to: extent)
            guard let m = CIFilter(name: "CIColorMatrix") else { return shifted }
            m.setValue(shifted, forKey: kCIInputImageKey)
            m.setValue(CIVector(x: r, y: 0, z: 0, w: 0), forKey: "inputRVector")
            m.setValue(CIVector(x: 0, y: g, z: 0, w: 0), forKey: "inputGVector")
            m.setValue(CIVector(x: 0, y: 0, z: b, w: 0), forKey: "inputBVector")
            m.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
            m.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBiasVector")
            return m.outputImage?.cropped(to: extent)
        }

        guard let ghostA = shiftedTinted(image, tx: dx, ty: dy, r: 0.42, g: 0.28, b: 0.16),
              let ghostB = shiftedTinted(image, tx: -dx * 0.9, ty: -dy * 1.1, r: 0.16, g: 0.30, b: 0.44),
              let addGhosts = CIFilter(name: "CIAdditionCompositing"),
              let radial = CIFilter(name: "CIRadialGradient"),
              let multiply = CIFilter(name: "CIMultiplyCompositing"),
              let screen = CIFilter(name: "CIScreenBlendMode") else {
            return image
        }

        addGhosts.setValue(ghostA, forKey: kCIInputImageKey)
        addGhosts.setValue(ghostB, forKey: kCIInputBackgroundImageKey)
        guard let ghosts = addGhosts.outputImage?.cropped(to: extent) else { return image }

        // Keep center clear for subject, prism refraction flares along edges
        let shortEdge = min(extent.width, extent.height)
        radial.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: "inputCenter")
        radial.setValue(shortEdge * 0.18, forKey: "inputRadius0")
        radial.setValue(shortEdge * 0.65, forKey: "inputRadius1")
        radial.setValue(CIColor(red: 0.08, green: 0.08, blue: 0.08, alpha: 1), forKey: "inputColor0")
        let edgeStrength: CGFloat = isLivePreview ? 0.72 : 0.85
        radial.setValue(CIColor(red: edgeStrength, green: edgeStrength, blue: edgeStrength, alpha: 1), forKey: "inputColor1")

        guard let mask = radial.outputImage?.cropped(to: extent) else { return image }
        multiply.setValue(ghosts, forKey: kCIInputImageKey)
        multiply.setValue(mask, forKey: kCIInputBackgroundImageKey)
        guard let maskedGhosts = multiply.outputImage?.cropped(to: extent) else { return image }

        screen.setValue(maskedGhosts, forKey: kCIInputImageKey)
        screen.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (screen.outputImage ?? image).cropped(to: extent)
    }

    private func applySoftFocusLens(to image: CIImage, extent: CGRect, isLivePreview: Bool) -> CIImage {
        let shortEdge = min(extent.width, extent.height)
        let sigma = Double(max(4.0, shortEdge * (isLivePreview ? 0.008 : 0.012)))
        let blurred = image.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: extent)

        guard let radial = CIFilter(name: "CIRadialGradient"),
              let blendMask = CIFilter(name: "CIBlendWithMask") else {
            return image
        }

        radial.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: "inputCenter")
        radial.setValue(shortEdge * 0.22, forKey: "inputRadius0")
        radial.setValue(shortEdge * 0.62, forKey: "inputRadius1")
        radial.setValue(CIColor(red: 0, green: 0, blue: 0, alpha: 1), forKey: "inputColor0")
        radial.setValue(CIColor(red: 0.82, green: 0.82, blue: 0.82, alpha: 1), forKey: "inputColor1")
        guard let mask = radial.outputImage?.cropped(to: extent) else { return image }

        blendMask.setValue(blurred, forKey: kCIInputImageKey)
        blendMask.setValue(image, forKey: kCIInputBackgroundImageKey)
        blendMask.setValue(mask, forKey: kCIInputMaskImageKey)
        return (blendMask.outputImage ?? image).cropped(to: extent)
    }

    private func applyHalation(to image: CIImage, extent: CGRect, amount: CGFloat, isLivePreview: Bool) -> CIImage {
        guard let thresholdMatrix = CIFilter(name: "CIColorMatrix"),
              let clamp = CIFilter(name: "CIColorClamp"),
              let addStages = CIFilter(name: "CIAdditionCompositing"),
              let screen = CIFilter(name: "CIScreenBlendMode") else {
            return image
        }

        let scale: CGFloat = 3.6 * amount
        thresholdMatrix.setValue(image, forKey: kCIInputImageKey)
        thresholdMatrix.setValue(CIVector(x: scale, y: 0, z: 0, w: 0), forKey: "inputRVector")
        thresholdMatrix.setValue(CIVector(x: 0, y: scale * 0.30, z: 0, w: 0), forKey: "inputGVector")
        thresholdMatrix.setValue(CIVector(x: 0, y: 0, z: scale * 0.05, w: 0), forKey: "inputBVector")
        thresholdMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        thresholdMatrix.setValue(
            CIVector(x: -0.72 * scale, y: -0.76 * scale * 0.30, z: -0.82 * scale * 0.05, w: 0),
            forKey: "inputBiasVector"
        )

        guard let hot = thresholdMatrix.outputImage else { return image }

        clamp.setValue(hot, forKey: kCIInputImageKey)
        clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
        clamp.setValue(CIVector(x: 0.72, y: 0.25, z: 0.08, w: 1), forKey: "inputMaxComponents")

        guard let clamped = clamp.outputImage else { return image }

        let shortEdge = min(extent.width, extent.height)
        let innerRadius = max(3.5, shortEdge * (isLivePreview ? 0.007 : 0.009))
        let outerRadius = max(8.0, shortEdge * (isLivePreview ? 0.018 : 0.026))

        let innerGlow = clamped
            .clampedToExtent()
            .applyingGaussianBlur(sigma: Double(innerRadius))
            .cropped(to: extent)
        let outerGlow = scaleRGB(
            clamped
                .clampedToExtent()
                .applyingGaussianBlur(sigma: Double(outerRadius))
                .cropped(to: extent),
            factor: 0.62
        )

        addStages.setValue(innerGlow, forKey: kCIInputImageKey)
        addStages.setValue(outerGlow, forKey: kCIInputBackgroundImageKey)
        guard let combinedHalation = addStages.outputImage?.cropped(to: extent) else { return image }

        screen.setValue(combinedHalation, forKey: kCIInputImageKey)
        screen.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (screen.outputImage ?? image).cropped(to: extent)
    }

    private func applyFlashColorGel(to image: CIImage, extent: CGRect, gel: FlashColorGel, intensity: CGFloat) -> CIImage {
        let hex = gel.hex
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0

        let maxDim = max(extent.width, extent.height)
        guard let radial = CIFilter(name: "CIRadialGradient"),
              let softLight = CIFilter(name: "CISoftLightBlendMode"),
              let screen = CIFilter(name: "CIScreenBlendMode") else {
            return image
        }

        radial.setValue(CIVector(x: extent.midX + extent.width * 0.06, y: extent.midY + extent.height * 0.05), forKey: "inputCenter")
        radial.setValue(maxDim * 0.08, forKey: "inputRadius0")
        radial.setValue(maxDim * 0.72, forKey: "inputRadius1")
        radial.setValue(CIColor(red: r, green: g, blue: b, alpha: intensity), forKey: "inputColor0")
        radial.setValue(CIColor(red: r * 0.25, green: g * 0.25, blue: b * 0.25, alpha: 0.16), forKey: "inputColor1")

        guard let wash = radial.outputImage?.cropped(to: extent) else { return image }

        var result = image
        softLight.setValue(wash, forKey: kCIInputImageKey)
        softLight.setValue(result, forKey: kCIInputBackgroundImageKey)
        if let softOut = softLight.outputImage {
            result = softOut.cropped(to: extent)
        }

        // Subtle luminous gel tint lift
        if let screenRadial = CIFilter(name: "CIRadialGradient") {
            screenRadial.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: "inputCenter")
            screenRadial.setValue(maxDim * 0.05, forKey: "inputRadius0")
            screenRadial.setValue(maxDim * 0.56, forKey: "inputRadius1")
            screenRadial.setValue(CIColor(red: r, green: g, blue: b, alpha: intensity * 0.36), forKey: "inputColor0")
            screenRadial.setValue(CIColor(red: r, green: g, blue: b, alpha: 0.0), forKey: "inputColor1")
            if let tintGrad = screenRadial.outputImage?.cropped(to: extent) {
                screen.setValue(tintGrad, forKey: kCIInputImageKey)
                screen.setValue(result, forKey: kCIInputBackgroundImageKey)
                if let out = screen.outputImage {
                    result = out.cropped(to: extent)
                }
            }
        }

        return result
    }

    private func applyOrganicFilmGrain(
        to image: CIImage,
        extent: CGRect,
        amount: CGFloat,
        grainSize: CGFloat,
        isLivePreview: Bool
    ) -> CIImage {
        guard let noiseGen = CIFilter(name: "CIRandomGenerator"),
              let noiseRaw = noiseGen.outputImage,
              let monoNoise = CIFilter(name: "CIColorMatrix"),
              let softLight = CIFilter(name: "CISoftLightBlendMode") else {
            return image
        }

        let baseScale: CGFloat = isLivePreview ? 1.15 : max(1.15, min(extent.width, extent.height) / 920.0)
        let effectiveScale = baseScale * max(0.75, grainSize * 1.45)
        let scaledNoise = noiseRaw.transformed(by: CGAffineTransform(scaleX: effectiveScale, y: effectiveScale))

        let shapedNoise: CIImage
        if !isLivePreview {
            shapedNoise = scaledNoise
                .cropped(to: extent.insetBy(dx: -4, dy: -4))
                .clampedToExtent()
                .applyingGaussianBlur(sigma: Double(max(0.35, grainSize * 0.62)))
                .cropped(to: extent)
        } else {
            shapedNoise = scaledNoise.cropped(to: extent)
        }

        let lum: CGFloat = 0.33
        monoNoise.setValue(shapedNoise, forKey: kCIInputImageKey)
        monoNoise.setValue(CIVector(x: lum, y: lum, z: lum, w: 0), forKey: "inputRVector")
        monoNoise.setValue(CIVector(x: lum, y: lum, z: lum, w: 0), forKey: "inputGVector")
        monoNoise.setValue(CIVector(x: lum, y: lum, z: lum, w: 0), forKey: "inputBVector")
        monoNoise.setValue(CIVector(x: 0, y: 0, z: 0, w: amount), forKey: "inputAVector")
        monoNoise.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBiasVector")

        guard let grained = monoNoise.outputImage?.cropped(to: extent) else { return image }

        softLight.setValue(grained, forKey: kCIInputImageKey)
        softLight.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (softLight.outputImage ?? image).cropped(to: extent)
    }

    private func applyLightLeak(
        to image: CIImage,
        extent: CGRect,
        style: LightLeakStyle,
        seed: Int,
        intensity: CGFloat
    ) -> CIImage {
        let w = extent.width
        let h = extent.height
        let maxDim = max(w, h)
        var result = image

        struct LeakBlob {
            let center: CGPoint
            let r0: CGFloat
            let r1: CGFloat
            let color: CIColor
        }

        var blobs: [LeakBlob] = []
        let variant = abs(seed) % 3

        switch style {
        case .off:
            return image
        case .warmEdge, .random where variant == 0:
            blobs = [
                LeakBlob(
                    center: CGPoint(x: extent.minX + w * 0.03, y: extent.minY + h * 0.56),
                    r0: maxDim * 0.04, r1: maxDim * 0.54,
                    color: CIColor(red: 1.0, green: 0.28, blue: 0.06, alpha: intensity * 0.80)
                ),
                LeakBlob(
                    center: CGPoint(x: extent.minX + w * 0.14, y: extent.minY + h * 0.24),
                    r0: maxDim * 0.02, r1: maxDim * 0.36,
                    color: CIColor(red: 1.0, green: 0.68, blue: 0.18, alpha: intensity * 0.54)
                )
            ]
        case .prismFlare, .random where variant == 1:
            blobs = [
                LeakBlob(
                    center: CGPoint(x: extent.maxX - w * 0.08, y: extent.maxY - h * 0.14),
                    r0: maxDim * 0.03, r1: maxDim * 0.45,
                    color: CIColor(red: 1.0, green: 0.25, blue: 0.62, alpha: intensity * 0.58)
                ),
                LeakBlob(
                    center: CGPoint(x: extent.maxX - w * 0.22, y: extent.maxY - h * 0.32),
                    r0: maxDim * 0.02, r1: maxDim * 0.34,
                    color: CIColor(red: 0.28, green: 0.78, blue: 1.0, alpha: intensity * 0.42)
                ),
                LeakBlob(
                    center: CGPoint(x: extent.minX + w * 0.12, y: extent.minY + h * 0.12),
                    r0: maxDim * 0.02, r1: maxDim * 0.30,
                    color: CIColor(red: 1.0, green: 0.78, blue: 0.24, alpha: intensity * 0.45)
                )
            ]
        default: // .vintageCorner or remaining .random variant
            blobs = [
                LeakBlob(
                    center: CGPoint(x: extent.maxX - w * 0.02, y: extent.minY + h * 0.22),
                    r0: maxDim * 0.05, r1: maxDim * 0.48,
                    color: CIColor(red: 0.98, green: 0.18, blue: 0.08, alpha: intensity * 0.76)
                ),
                LeakBlob(
                    center: CGPoint(x: extent.maxX - w * 0.15, y: extent.minY + h * 0.06),
                    r0: maxDim * 0.02, r1: maxDim * 0.30,
                    color: CIColor(red: 1.0, green: 0.62, blue: 0.16, alpha: intensity * 0.48)
                )
            ]
        }

        for blob in blobs {
            guard let radial = CIFilter(name: "CIRadialGradient"),
                  let screen = CIFilter(name: "CIScreenBlendMode") else { continue }
            radial.setValue(CIVector(x: blob.center.x, y: blob.center.y), forKey: "inputCenter")
            radial.setValue(blob.r0, forKey: "inputRadius0")
            radial.setValue(blob.r1, forKey: "inputRadius1")
            radial.setValue(blob.color, forKey: "inputColor0")
            radial.setValue(CIColor(red: blob.color.red, green: blob.color.green, blue: blob.color.blue, alpha: 0.0), forKey: "inputColor1")

            if let grad = radial.outputImage?.cropped(to: extent) {
                screen.setValue(grad, forKey: kCIInputImageKey)
                screen.setValue(result, forKey: kCIInputBackgroundImageKey)
                if let blended = screen.outputImage {
                    result = blended.cropped(to: extent)
                }
            }
        }

        return result
    }

    private func applyDustAndScratches(to image: CIImage, extent: CGRect, seed: Int, alpha: CGFloat) -> CIImage {
        let variant = abs(seed) % 4
        let overlay = cachedDustOverlay(variant: variant)

        let scaleX = extent.width / overlay.extent.width
        let scaleY = extent.height / overlay.extent.height
        let transformed = overlay
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            .transformed(by: CGAffineTransform(translationX: extent.origin.x, y: extent.origin.y))
            .cropped(to: extent)

        let scaled = scaleRGB(transformed, factor: alpha)
        guard let screen = CIFilter(name: "CIScreenBlendMode") else { return image }
        screen.setValue(scaled, forKey: kCIInputImageKey)
        screen.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (screen.outputImage ?? image).cropped(to: extent)
    }

    private func cachedDustOverlay(variant: Int) -> CIImage {
        dustLock.lock()
        if let existing = dustOverlayCache[variant] {
            dustLock.unlock()
            return existing
        }
        dustLock.unlock()

        let dim: CGFloat = 1024
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: dim, height: dim), format: format)

        let rendered = renderer.image { ctx in
            let cgCtx = ctx.cgContext
            UIColor.black.setFill()
            cgCtx.fill(CGRect(x: 0, y: 0, width: dim, height: dim))

            var rng: UInt64 = UInt64(0x9E37_79B9_7F4A_7C15) ^ UInt64(variant &* 0x45D9_F3B)
            func nextUnit() -> CGFloat {
                rng = rng &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((rng >> 33) & 0xFFFF_FFFF) / CGFloat(0xFFFF_FFFF)
            }

            // Fine white/silver dust specks
            for _ in 0..<85 {
                let x = nextUnit() * dim
                let y = nextUnit() * dim
                let r = 0.7 + nextUnit() * 1.9
                let bright = 0.45 + nextUnit() * 0.55
                UIColor(white: bright, alpha: 1.0).setFill()
                cgCtx.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r * (0.7 + nextUnit() * 0.7)))
            }

            // Tiny organic lint fibers
            for _ in 0..<10 {
                let x0 = nextUnit() * dim
                let y0 = nextUnit() * dim
                let len = 8.0 + nextUnit() * 24.0
                let ang = nextUnit() * .pi * 2.0
                let cx = x0 + cos(ang + 0.6) * (len * 0.5)
                let cy = y0 + sin(ang + 0.6) * (len * 0.5)
                let x1 = x0 + cos(ang) * len
                let y1 = y0 + sin(ang) * len

                let path = UIBezierPath()
                path.move(to: CGPoint(x: x0, y: y0))
                path.addQuadCurve(to: CGPoint(x: x1, y: y1), controlPoint: CGPoint(x: cx, y: cy))
                path.lineWidth = 0.8 + nextUnit() * 0.8
                UIColor(white: 0.75 + nextUnit() * 0.25, alpha: 0.85).setStroke()
                path.stroke()
            }

            // Faint vertical negative transport scratches
            for _ in 0..<3 {
                let x = nextUnit() * dim
                let yStart = nextUnit() * (dim * 0.45)
                let yEnd = yStart + dim * (0.25 + nextUnit() * 0.45)
                let path = UIBezierPath()
                path.move(to: CGPoint(x: x, y: yStart))
                path.addLine(to: CGPoint(x: x + (nextUnit() - 0.5) * 3.0, y: yEnd))
                path.lineWidth = 0.85
                UIColor(white: 0.45, alpha: 0.55).setStroke()
                path.stroke()
            }
        }

        let ciOverlay = CIImage(image: rendered) ?? CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: dim, height: dim))
        dustLock.lock()
        dustOverlayCache[variant] = ciOverlay
        dustLock.unlock()
        return ciOverlay
    }

    private func scaleRGB(_ image: CIImage, factor: CGFloat) -> CIImage {
        guard let matrix = CIFilter(name: "CIColorMatrix") else { return image }
        matrix.setValue(image, forKey: kCIInputImageKey)
        matrix.setValue(CIVector(x: factor, y: 0, z: 0, w: 0), forKey: "inputRVector")
        matrix.setValue(CIVector(x: 0, y: factor, z: 0, w: 0), forKey: "inputGVector")
        matrix.setValue(CIVector(x: 0, y: 0, z: factor, w: 0), forKey: "inputBVector")
        matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBiasVector")
        return matrix.outputImage ?? image
    }

    // MARK: - Quartz LED Date Stamp Overlay

    private func renderQuartzDateStamp(
        onto image: UIImage,
        text: String,
        rightInsetRatio: CGFloat = 0.055,
        bottomInsetRatio: CGFloat = 0.048
    ) -> UIImage {
        let size = image.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            image.draw(in: CGRect(origin: .zero, size: size))

            let shortEdge = min(size.width, size.height)
            let fontSize = max(24.0, shortEdge * 0.042)
            let font = UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .bold)

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .right

            let outerShadow = NSShadow()
            outerShadow.shadowColor = UIColor(red: 1.0, green: 0.24, blue: 0.04, alpha: 0.92)
            outerShadow.shadowBlurRadius = fontSize * 0.38
            outerShadow.shadowOffset = .zero

            let glowAttrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: UIColor(red: 1.0, green: 0.42, blue: 0.14, alpha: 0.88),
                .kern: fontSize * 0.08,
                .paragraphStyle: paragraph,
                .shadow: outerShadow
            ]

            let coreShadow = NSShadow()
            coreShadow.shadowColor = UIColor(red: 1.0, green: 0.56, blue: 0.18, alpha: 0.75)
            coreShadow.shadowBlurRadius = fontSize * 0.12
            coreShadow.shadowOffset = .zero

            let coreAttrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: UIColor(red: 1.0, green: 0.78, blue: 0.44, alpha: 0.92),
                .kern: fontSize * 0.08,
                .paragraphStyle: paragraph,
                .shadow: coreShadow
            ]

            let nsText = text as NSString
            let textSize = nsText.size(withAttributes: glowAttrs)
            let drawOrigin = CGPoint(
                x: size.width - textSize.width - size.width * rightInsetRatio,
                y: size.height - textSize.height - size.height * bottomInsetRatio
            )

            ctx.cgContext.saveGState()
            ctx.cgContext.setBlendMode(.screen)
            nsText.draw(at: drawOrigin, withAttributes: glowAttrs)
            nsText.draw(at: drawOrigin, withAttributes: coreAttrs)
            ctx.cgContext.restoreGState()
        }
    }

    // MARK: - Instant Polaroid Frame (INST C)

    private func renderInstantPolaroidFrame(
        around photo: UIImage,
        brandTitle: String,
        dateStamp: DateStampMode,
        date: Date
    ) -> UIImage {
        let photoW = photo.size.width
        let photoH = photo.size.height
        let sideMargin = round(photoW * 0.072)
        let topMargin = round(photoW * 0.082)
        let bottomMargin = round(photoW * 0.265)

        let totalW = photoW + sideMargin * 2
        let totalH = photoH + topMargin + bottomMargin

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: totalW, height: totalH), format: format)
        return renderer.image { ctx in
            let cgCtx = ctx.cgContext

            UIColor(red: 0.962, green: 0.950, blue: 0.925, alpha: 1.0).setFill()
            cgCtx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

            let gradColors = [
                UIColor(red: 0.985, green: 0.975, blue: 0.955, alpha: 0.65).cgColor,
                UIColor(red: 0.915, green: 0.895, blue: 0.855, alpha: 0.65).cgColor
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: srgbColorSpace, colors: gradColors, locations: [0.0, 1.0]) {
                cgCtx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: totalW, y: totalH), options: [])
            }

            let photoRect = CGRect(x: sideMargin, y: topMargin, width: photoW, height: photoH)

            UIColor(white: 0.0, alpha: 0.16).setFill()
            cgCtx.fill(photoRect.insetBy(dx: -4, dy: -4))
            photo.draw(in: photoRect)

            UIColor(white: 0.0, alpha: 0.22).setStroke()
            cgCtx.setLineWidth(2.5)
            cgCtx.stroke(photoRect)

            let brandAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: max(20, photoW * 0.025), weight: .semibold),
                .foregroundColor: UIColor(red: 0.44, green: 0.42, blue: 0.39, alpha: 0.56),
                .kern: 3.0
            ]
            (brandTitle as NSString).draw(
                at: CGPoint(x: sideMargin + 4, y: totalH - bottomMargin * 0.56),
                withAttributes: brandAttrs
            )

            if let stampText = dateStamp.formattedText(for: date) {
                let dateAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedSystemFont(ofSize: max(22, photoW * 0.032), weight: .medium),
                    .foregroundColor: UIColor(red: 0.34, green: 0.32, blue: 0.30, alpha: 0.72),
                    .kern: 1.5
                ]
                let nsDate = stampText as NSString
                let dateSize = nsDate.size(withAttributes: dateAttrs)
                nsDate.draw(
                    at: CGPoint(x: totalW - sideMargin - dateSize.width - 4, y: totalH - bottomMargin * 0.58),
                    withAttributes: dateAttrs
                )
            }
        }
    }

    // MARK: - Instax Mini Glossy White Card Frame (MINI 90)

    private func renderInstaxMiniFrame(
        around photo: UIImage,
        dateStamp: DateStampMode,
        date: Date
    ) -> UIImage {
        let photoW = photo.size.width
        let photoH = photo.size.height
        let sideMargin = round(photoW * 0.088)
        let topMargin = round(photoW * 0.11)
        let bottomMargin = round(photoW * 0.30)

        let totalW = photoW + sideMargin * 2
        let totalH = photoH + topMargin + bottomMargin

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: totalW, height: totalH), format: format)
        return renderer.image { ctx in
            let cgCtx = ctx.cgContext

            UIColor(red: 0.985, green: 0.986, blue: 0.990, alpha: 1.0).setFill()
            cgCtx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

            let photoRect = CGRect(x: sideMargin, y: topMargin, width: photoW, height: photoH)

            UIColor(white: 0.0, alpha: 0.14).setFill()
            let roundedWindow = UIBezierPath(roundedRect: photoRect.insetBy(dx: -2, dy: -2), cornerRadius: 8)
            roundedWindow.fill()

            cgCtx.saveGState()
            UIBezierPath(roundedRect: photoRect, cornerRadius: 6).addClip()
            photo.draw(in: photoRect)
            cgCtx.restoreGState()

            if let stampText = dateStamp.formattedText(for: date) {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedSystemFont(ofSize: max(22, photoW * 0.030), weight: .regular),
                    .foregroundColor: UIColor(red: 0.54, green: 0.56, blue: 0.60, alpha: 0.72),
                    .kern: 2.0
                ]
                let nsDate = stampText as NSString
                let sz = nsDate.size(withAttributes: attrs)
                nsDate.draw(
                    at: CGPoint(x: (totalW - sz.width) * 0.5, y: totalH - bottomMargin * 0.56),
                    withAttributes: attrs
                )
            }
        }
    }

    // MARK: - 35mm Perforated Film Strip Frame (135 NEGA)

    private func render35mmSprocketFrame(around photo: UIImage, frameNumber: Int) -> UIImage {
        let photoW = photo.size.width
        let photoH = photo.size.height
        let sideStrip = round(photoW * 0.145)
        let topBottomGap = round(photoW * 0.055)

        let totalW = photoW + sideStrip * 2
        let totalH = photoH + topBottomGap * 2

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: totalW, height: totalH), format: format)
        return renderer.image { ctx in
            let cgCtx = ctx.cgContext

            UIColor(red: 0.055, green: 0.052, blue: 0.050, alpha: 1.0).setFill()
            cgCtx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

            let photoRect = CGRect(x: sideStrip, y: topBottomGap, width: photoW, height: photoH)
            photo.draw(in: photoRect)

            UIColor(white: 0.0, alpha: 0.4).setStroke()
            cgCtx.setLineWidth(3)
            cgCtx.stroke(photoRect)

            let holeW = sideStrip * 0.42
            let holeH = holeW * 1.48
            let holeRadius = holeW * 0.22
            let holeCount = 8
            let pitch = totalH / CGFloat(holeCount)
            let leftHoleX = sideStrip * 0.24
            let rightHoleX = totalW - sideStrip + sideStrip * 0.34

            UIColor(red: 0.94, green: 0.92, blue: 0.88, alpha: 0.92).setFill()
            for i in 0..<holeCount {
                let y = pitch * (CGFloat(i) + 0.5) - holeH * 0.5
                UIBezierPath(roundedRect: CGRect(x: leftHoleX, y: y, width: holeW, height: holeH), cornerRadius: holeRadius).fill()
                UIBezierPath(roundedRect: CGRect(x: rightHoleX, y: y, width: holeW, height: holeH), cornerRadius: holeRadius).fill()
            }

            let num = max(1, (frameNumber % 36) + 1)
            let rebateShadow = NSShadow()
            rebateShadow.shadowColor = UIColor(red: 1.0, green: 0.38, blue: 0.05, alpha: 0.75)
            rebateShadow.shadowBlurRadius = 6.0
            rebateShadow.shadowOffset = .zero

            let rebateColor = UIColor(red: 0.98, green: 0.58, blue: 0.20, alpha: 0.88)
            let rebateFont = UIFont.monospacedSystemFont(ofSize: max(18, sideStrip * 0.17), weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: rebateFont,
                .foregroundColor: rebateColor,
                .kern: 1.5,
                .shadow: rebateShadow
            ]

            let leftMark = String(format: "LUMA 400-36   ◀ %02dA", num)
            let rightMark = String(format: "DX 135   %02d ▶   FILM", num)

            cgCtx.saveGState()
            cgCtx.translateBy(x: sideStrip * 0.86, y: totalH * 0.64)
            cgCtx.rotate(by: -.pi / 2)
            (leftMark as NSString).draw(at: .zero, withAttributes: attrs)
            cgCtx.restoreGState()

            cgCtx.saveGState()
            cgCtx.translateBy(x: totalW - sideStrip * 0.86, y: totalH * 0.36)
            cgCtx.rotate(by: .pi / 2)
            (rightMark as NSString).draw(at: .zero, withAttributes: attrs)
            cgCtx.restoreGState()
        }
    }

    // MARK: - 2.39:1 Cinema Anamorphic Letterbox Frame (KINO 239)

    private func renderCinemaAnamorphicFrame(around photo: UIImage, code: String, frameNumber: Int) -> UIImage {
        let photoW = photo.size.width
        let photoH = photo.size.height
        let sideBar = round(photoW * 0.035)
        let totalW = photoW + sideBar * 2
        // Frame inside a cinematic 16:10 / 4:3 dark theater matte so letterbox bars are substantial
        let totalH = max(photoH + round(photoW * 0.32), round(totalW * 0.75))
        let topBar = round((totalH - photoH) * 0.5)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: totalW, height: totalH), format: format)
        return renderer.image { ctx in
            let cgCtx = ctx.cgContext
            UIColor(red: 0.035, green: 0.035, blue: 0.040, alpha: 1.0).setFill()
            cgCtx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

            let gateRect = CGRect(x: sideBar, y: topBar, width: photoW, height: photoH)
            cgCtx.saveGState()
            UIBezierPath(roundedRect: gateRect, cornerRadius: round(photoW * 0.012)).addClip()
            photo.draw(in: gateRect)
            cgCtx.restoreGState()

            let font = UIFont.monospacedSystemFont(ofSize: max(18, photoW * 0.019), weight: .bold)
            let amber = UIColor(red: 0.96, green: 0.72, blue: 0.22, alpha: 0.78)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: amber,
                .kern: 2.0
            ]

            let leftTop = "\(code)  •  2.39:1 ANAMORPHIC"
            let rightBottom = String(format: "24FPS   SCENE %03d", max(1, frameNumber))
            (leftTop as NSString).draw(at: CGPoint(x: sideBar + 8, y: topBar * 0.42), withAttributes: attrs)

            let rbSize = (rightBottom as NSString).size(withAttributes: attrs)
            (rightBottom as NSString).draw(
                at: CGPoint(x: totalW - sideBar - rbSize.width - 8, y: totalH - topBar * 0.58),
                withAttributes: attrs
            )
        }
    }

    // MARK: - Vintage 35mm Cardboard Slide Mount (SLIDE 64)

    private func renderSlideMountFrame(
        around photo: UIImage,
        code: String,
        dateStamp: DateStampMode,
        date: Date,
        frameNumber: Int
    ) -> UIImage {
        let photoW = photo.size.width
        let photoH = photo.size.height
        let sideMargin = round(photoW * 0.145)
        let topMargin = round(photoW * 0.165)
        let bottomMargin = round(photoW * 0.165)

        let totalW = photoW + sideMargin * 2
        let totalH = photoH + topMargin + bottomMargin

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: totalW, height: totalH), format: format)
        return renderer.image { ctx in
            let cgCtx = ctx.cgContext

            // Warm vintage paperboard base
            UIColor(red: 0.925, green: 0.905, blue: 0.862, alpha: 1.0).setFill()
            cgCtx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

            // Subtle embossed cardboard border crease
            let outerCrease = CGRect(x: sideMargin * 0.25, y: topMargin * 0.25, width: totalW - sideMargin * 0.5, height: totalH - topMargin * 0.5)
            UIColor(red: 0.78, green: 0.75, blue: 0.70, alpha: 0.55).setStroke()
            cgCtx.setLineWidth(3.0)
            UIBezierPath(roundedRect: outerCrease, cornerRadius: round(photoW * 0.02)).stroke()

            let photoRect = CGRect(x: sideMargin, y: topMargin, width: photoW, height: photoH)
            let cornerR = round(photoW * 0.025)

            // Recessed shadow edge
            UIColor(white: 0.0, alpha: 0.24).setFill()
            UIBezierPath(roundedRect: photoRect.insetBy(dx: -4, dy: -4), cornerRadius: cornerR + 2).fill()

            cgCtx.saveGState()
            UIBezierPath(roundedRect: photoRect, cornerRadius: cornerR).addClip()
            photo.draw(in: photoRect)
            cgCtx.restoreGState()

            let stampRed = UIColor(red: 0.78, green: 0.18, blue: 0.16, alpha: 0.78)
            let darkInk = UIColor(red: 0.24, green: 0.23, blue: 0.21, alpha: 0.72)

            let topAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: max(20, photoW * 0.026), weight: .heavy),
                .foregroundColor: stampRed,
                .kern: 2.5
            ]
            ("\(code)  •  TRANSPARENCY" as NSString).draw(
                at: CGPoint(x: sideMargin, y: topMargin * 0.48),
                withAttributes: topAttrs
            )

            let numText = String(format: "%02d", max(1, (frameNumber % 36) + 1))
            let numAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: max(22, photoW * 0.028), weight: .bold),
                .foregroundColor: darkInk
            ]
            let numSize = (numText as NSString).size(withAttributes: numAttrs)
            (numText as NSString).draw(
                at: CGPoint(x: totalW - sideMargin - numSize.width, y: topMargin * 0.46),
                withAttributes: numAttrs
            )

            if let stampText = dateStamp.formattedText(for: date) {
                let botAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedSystemFont(ofSize: max(20, photoW * 0.025), weight: .medium),
                    .foregroundColor: darkInk,
                    .kern: 1.8
                ]
                (stampText as NSString).draw(
                    at: CGPoint(x: sideMargin, y: totalH - bottomMargin * 0.62),
                    withAttributes: botAttrs
                )
            }
        }
    }
}

// MARK: - UIImage Orientation & Geometry Utilities

extension UIImage {
    func normalizedUpOrientation() -> UIImage {
        if imageOrientation == .up { return self }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    func resizedToMaxDimension(_ maxDim: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDim, longest > 0 else { return self }
        let scaleFactor = maxDim / longest
        let newSize = CGSize(width: round(size.width * scaleFactor), height: round(size.height * scaleFactor))
        return resizedToExactSize(newSize)
    }

    func resizedToExactSize(_ targetSize: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    func croppedToAspect(targetWidthToHeight: CGFloat, preserveLandscape: Bool = true) -> UIImage {
        guard size.width > 0, size.height > 0, let cgImg = self.cgImage else { return self }

        let imgW = CGFloat(cgImg.width)
        let imgH = CGFloat(cgImg.height)
        let currentRatio = imgW / imgH

        let desiredRatio: CGFloat
        if preserveLandscape && currentRatio > 1.05 && targetWidthToHeight < 1.0 {
            desiredRatio = 1.0 / targetWidthToHeight
        } else {
            desiredRatio = targetWidthToHeight
        }

        var cropRect: CGRect
        if currentRatio > desiredRatio {
            let newW = imgH * desiredRatio
            let offsetX = (imgW - newW) * 0.5
            cropRect = CGRect(x: offsetX, y: 0, width: newW, height: imgH)
        } else {
            let newH = imgW / desiredRatio
            let offsetY = (imgH - newH) * 0.5
            cropRect = CGRect(x: 0, y: offsetY, width: imgW, height: newH)
        }

        cropRect = cropRect.integral
        guard let croppedCG = cgImg.cropping(to: cropRect) else { return self }
        return UIImage(cgImage: croppedCG, scale: 1.0, orientation: .up)
    }
}
