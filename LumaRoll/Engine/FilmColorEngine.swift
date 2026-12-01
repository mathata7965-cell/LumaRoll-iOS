import UIKit
import CoreImage
import Metal

final class FilmColorEngine {
    static let shared = FilmColorEngine()

    let mtlDevice: MTLDevice?
    let ciContext: CIContext
    private let srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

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

    func applyLivePreview(
        to input: CIImage,
        profile: CameraProfile,
        lightLeakEnabled: Bool,
        grainMultiplier: CGFloat
    ) -> CIImage {
        return applyCoreFilmPipeline(
            to: input,
            profile: profile,
            lightLeakEnabled: lightLeakEnabled,
            lightLeakSeed: 42,
            grainMultiplier: grainMultiplier,
            isLivePreview: true
        )
    }

    // MARK: - Single Photo Full-Resolution Development

    func developPhoto(_ rawImage: UIImage, options: FilmRenderOptions, frameNumber: Int = 1) -> UIImage {
        let normalized = rawImage.normalizedUpOrientation().resizedToMaxDimension(2400)
        let targetAspect = desiredAspectRatio(for: options)
        let preserveLandscape = !options.profile.locksAspectRatio

        let cropped = normalized.croppedToAspect(
            targetWidthToHeight: targetAspect,
            preserveLandscape: preserveLandscape
        )
        guard let ciInput = CIImage(image: cropped) else { return cropped }

        let processedCI = applyCoreFilmPipeline(
            to: ciInput,
            profile: options.profile,
            lightLeakEnabled: options.lightLeakEnabled,
            lightLeakSeed: options.lightLeakSeed,
            grainMultiplier: options.grainMultiplier,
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
        let preserveLandscape = !options.profile.locksAspectRatio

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

        // Authentic film double-exposure blending (softly attenuated screen exposure)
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
            lightLeakEnabled: options.lightLeakEnabled,
            lightLeakSeed: options.lightLeakSeed,
            grainMultiplier: options.grainMultiplier,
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
            profile: options.profile,
            lightLeakEnabled: options.lightLeakEnabled,
            lightLeakSeed: options.lightLeakSeed,
            grainMultiplier: options.grainMultiplier
        )
        let rightDeveloped = applyPipelineToUIImage(
            rightMatched,
            profile: options.profile,
            lightLeakEnabled: options.lightLeakEnabled,
            lightLeakSeed: options.lightLeakSeed + 37,
            grainMultiplier: options.grainMultiplier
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
        if options.profile.isFisheye { return 1.0 }
        switch options.profile.lutSpec.frameStyle {
        case .instantPolaroid: return 4.0 / 4.6
        case .instaxMini: return 3.0 / 4.0
        case .halfFrameDiptych: return 2.0 / 3.0
        case .filmSprocket135: return 2.0 / 3.0
        case .none: return options.aspectRatio.portraitWidthToHeight
        }
    }

    private func applyFinishingFrameAndStamp(
        to developed: UIImage,
        options: FilmRenderOptions,
        frameNumber: Int
    ) -> UIImage {
        switch options.profile.lutSpec.frameStyle {
        case .instantPolaroid:
            return renderInstantPolaroidFrame(
                around: developed,
                brandTitle: "INST C  •  LUMAROLL",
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
        case .none, .halfFrameDiptych:
            if let stampText = options.dateStamp.formattedText(for: options.captureDate) {
                return renderQuartzDateStamp(onto: developed, text: stampText)
            }
            return developed
        }
    }

    private func applyPipelineToUIImage(
        _ image: UIImage,
        profile: CameraProfile,
        lightLeakEnabled: Bool,
        lightLeakSeed: Int,
        grainMultiplier: CGFloat
    ) -> UIImage {
        guard let ciInput = CIImage(image: image) else { return image }
        let processed = applyCoreFilmPipeline(
            to: ciInput,
            profile: profile,
            lightLeakEnabled: lightLeakEnabled,
            lightLeakSeed: lightLeakSeed,
            grainMultiplier: grainMultiplier,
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
        lightLeakEnabled: Bool,
        lightLeakSeed: Int,
        grainMultiplier: CGFloat,
        isLivePreview: Bool
    ) -> CIImage {
        let extent = input.extent
        guard extent.width > 1 && extent.height > 1 else { return input }

        let spec = profile.lutSpec
        var current = input

        // 1. Real-Time Optical Fisheye Lens Distortion (Lomo Fisheye)
        if spec.isFisheye {
            current = applyFisheyeOptics(to: current, extent: extent)
        }

        // 2. GPU 32x32x32 3D Color Lookup Table (Core Film Emulsion Color Science)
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

        // 3. Subtle Optical Chromatic Aberration (full-res & fisheye)
        if spec.chromaticAberration > 0.08 && (!isLivePreview || spec.isFisheye) {
            current = applyChromaticAberration(
                to: current,
                extent: extent,
                strength: spec.chromaticAberration * (isLivePreview ? 0.65 : 1.0)
            )
        }

        // 4. Black-Mist Soft Highlight Bloom
        if spec.bloomAmount > 0.02, let bloom = CIFilter(name: "CIBloom") {
            let radius = max(5.0, min(extent.width, extent.height) * (isLivePreview ? 0.014 : 0.018))
            bloom.setValue(current, forKey: kCIInputImageKey)
            bloom.setValue(radius, forKey: kCIInputRadiusKey)
            bloom.setValue(spec.bloomAmount * (isLivePreview ? 0.80 : 1.0), forKey: kCIInputIntensityKey)
            if let out = bloom.outputImage {
                current = out.cropped(to: extent)
            }
        }

        // 5. True Cinema Red-Orange Highlight Halation (iconic on 800T / NTC 16 / CPM35)
        if spec.halationAmount > 0.05 && !spec.isMonochrome {
            current = applyHalation(
                to: current,
                extent: extent,
                amount: spec.halationAmount * (isLivePreview ? 0.78 : 1.0),
                isLivePreview: isLivePreview
            )
        }

        // 6. Clumped Organic Silver-Halide Film Grain
        let effectiveGrain = min(0.42, spec.grainAmount * grainMultiplier)
        if effectiveGrain > 0.01 {
            current = applyOrganicFilmGrain(
                to: current,
                extent: extent,
                amount: isLivePreview ? effectiveGrain * 0.68 : effectiveGrain,
                grainSize: spec.grainSize,
                isLivePreview: isLivePreview
            )
        }

        // 7. Optical Lens Vignette (+ circular fisheye barrel falloff)
        if spec.vignetteIntensity > 0.01, let vignette = CIFilter(name: "CIVignette") {
            vignette.setValue(current, forKey: kCIInputImageKey)
            vignette.setValue(spec.vignetteIntensity, forKey: kCIInputIntensityKey)
            vignette.setValue(spec.vignetteRadius, forKey: kCIInputRadiusKey)
            if let out = vignette.outputImage {
                current = out.cropped(to: extent)
            }
        }

        if spec.isFisheye {
            current = applyFisheyeCircularMask(to: current, extent: extent)
        }

        // 8. Procedural Organic Warm Film Light Leak
        if lightLeakEnabled {
            current = applyLightLeak(
                to: current,
                extent: extent,
                seed: lightLeakSeed,
                intensity: isLivePreview ? 0.42 : 0.74
            )
        }

        return current.cropped(to: extent)
    }

    // MARK: - Optical Effects

    private func applyFisheyeOptics(to image: CIImage, extent: CGRect) -> CIImage {
        guard let bump = CIFilter(name: "CIBumpDistortion") else { return image }
        let radius = min(extent.width, extent.height) * 0.68
        bump.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
        bump.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: kCIInputCenterKey)
        bump.setValue(radius, forKey: kCIInputRadiusKey)
        bump.setValue(0.58, forKey: kCIInputScaleKey)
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
        radial.setValue(shortEdge * 0.62, forKey: "inputRadius1")
        radial.setValue(CIColor(red: 1, green: 1, blue: 1, alpha: 1), forKey: "inputColor0")
        radial.setValue(CIColor(red: 0.03, green: 0.03, blue: 0.04, alpha: 1), forKey: "inputColor1")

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

    private func applyHalation(to image: CIImage, extent: CGRect, amount: CGFloat, isLivePreview: Bool) -> CIImage {
        guard let thresholdMatrix = CIFilter(name: "CIColorMatrix"),
              let clamp = CIFilter(name: "CIColorClamp"),
              let screen = CIFilter(name: "CIScreenBlendMode") else {
            return image
        }

        let scale: CGFloat = 3.4 * amount
        thresholdMatrix.setValue(image, forKey: kCIInputImageKey)
        thresholdMatrix.setValue(CIVector(x: scale, y: 0, z: 0, w: 0), forKey: "inputRVector")
        thresholdMatrix.setValue(CIVector(x: 0, y: scale * 0.34, z: 0, w: 0), forKey: "inputGVector")
        thresholdMatrix.setValue(CIVector(x: 0, y: 0, z: scale * 0.06, w: 0), forKey: "inputBVector")
        thresholdMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        thresholdMatrix.setValue(
            CIVector(x: -0.73 * scale, y: -0.77 * scale * 0.34, z: -0.82 * scale * 0.06, w: 0),
            forKey: "inputBiasVector"
        )

        guard let hot = thresholdMatrix.outputImage else { return image }

        clamp.setValue(hot, forKey: kCIInputImageKey)
        clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
        clamp.setValue(CIVector(x: 0.78, y: 0.30, z: 0.10, w: 1), forKey: "inputMaxComponents")

        guard let clamped = clamp.outputImage else { return image }

        let blurRadius = max(6.0, min(extent.width, extent.height) * (isLivePreview ? 0.015 : 0.022))
        let blurred = clamped
            .clampedToExtent()
            .applyingGaussianBlur(sigma: Double(blurRadius))
            .cropped(to: extent)

        screen.setValue(blurred, forKey: kCIInputImageKey)
        screen.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (screen.outputImage ?? image).cropped(to: extent)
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

        // Subtle organic emulsion clumping (softens harsh single-pixel digital speckle on full-res)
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

    private func applyLightLeak(to image: CIImage, extent: CGRect, seed: Int, intensity: CGFloat) -> CIImage {
        let w = extent.width
        let h = extent.height
        let style = abs(seed) % 4

        let primaryCenter: CGPoint
        let secondaryCenter: CGPoint
        switch style {
        case 0:
            primaryCenter = CGPoint(x: extent.minX + w * 0.04, y: extent.minY + h * 0.58)
            secondaryCenter = CGPoint(x: extent.minX + w * 0.14, y: extent.minY + h * 0.28)
        case 1:
            primaryCenter = CGPoint(x: extent.maxX - w * 0.05, y: extent.maxY - h * 0.18)
            secondaryCenter = CGPoint(x: extent.maxX - w * 0.12, y: extent.maxY - h * 0.45)
        case 2:
            primaryCenter = CGPoint(x: extent.minX + w * 0.12, y: extent.minY + h * 0.10)
            secondaryCenter = CGPoint(x: extent.minX + w * 0.35, y: extent.minY + h * 0.04)
        default:
            primaryCenter = CGPoint(x: extent.maxX - w * 0.03, y: extent.minY + h * 0.42)
            secondaryCenter = CGPoint(x: extent.maxX - w * 0.08, y: extent.minY + h * 0.72)
        }

        let maxDim = max(w, h)
        var result = image

        if let radial1 = CIFilter(name: "CIRadialGradient"),
           let screen1 = CIFilter(name: "CIScreenBlendMode") {
            radial1.setValue(CIVector(x: primaryCenter.x, y: primaryCenter.y), forKey: "inputCenter")
            radial1.setValue(maxDim * 0.04, forKey: "inputRadius0")
            radial1.setValue(maxDim * 0.52, forKey: "inputRadius1")
            radial1.setValue(CIColor(red: 1.0, green: 0.28, blue: 0.07, alpha: intensity * 0.76), forKey: "inputColor0")
            radial1.setValue(CIColor(red: 1.0, green: 0.28, blue: 0.07, alpha: 0.0), forKey: "inputColor1")

            if let grad1 = radial1.outputImage?.cropped(to: extent) {
                screen1.setValue(grad1, forKey: kCIInputImageKey)
                screen1.setValue(result, forKey: kCIInputBackgroundImageKey)
                if let blended = screen1.outputImage {
                    result = blended.cropped(to: extent)
                }
            }
        }

        if let radial2 = CIFilter(name: "CIRadialGradient"),
           let screen2 = CIFilter(name: "CIScreenBlendMode") {
            radial2.setValue(CIVector(x: secondaryCenter.x, y: secondaryCenter.y), forKey: "inputCenter")
            radial2.setValue(maxDim * 0.02, forKey: "inputRadius0")
            radial2.setValue(maxDim * 0.36, forKey: "inputRadius1")
            radial2.setValue(CIColor(red: 1.0, green: 0.68, blue: 0.20, alpha: intensity * 0.52), forKey: "inputColor0")
            radial2.setValue(CIColor(red: 1.0, green: 0.68, blue: 0.20, alpha: 0.0), forKey: "inputColor1")

            if let grad2 = radial2.outputImage?.cropped(to: extent) {
                screen2.setValue(grad2, forKey: kCIInputImageKey)
                screen2.setValue(result, forKey: kCIInputBackgroundImageKey)
                if let blended = screen2.outputImage {
                    result = blended.cropped(to: extent)
                }
            }
        }

        return result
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
                UIColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 0.55).cgColor,
                UIColor(red: 0.92, green: 0.90, blue: 0.86, alpha: 0.55).cgColor
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: srgbColorSpace, colors: gradColors, locations: [0.0, 1.0]) {
                cgCtx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: totalW, y: totalH), options: [])
            }

            let photoRect = CGRect(x: sideMargin, y: topMargin, width: photoW, height: photoH)

            UIColor(white: 0.0, alpha: 0.14).setFill()
            cgCtx.fill(photoRect.insetBy(dx: -3, dy: -3))
            photo.draw(in: photoRect)

            UIColor(white: 0.0, alpha: 0.18).setStroke()
            cgCtx.setLineWidth(2.5)
            cgCtx.stroke(photoRect)

            let brandAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: max(20, photoW * 0.025), weight: .semibold),
                .foregroundColor: UIColor(red: 0.48, green: 0.46, blue: 0.43, alpha: 0.48),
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

            // Crisp glossy white Instax card stock
            UIColor(red: 0.985, green: 0.986, blue: 0.990, alpha: 1.0).setFill()
            cgCtx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

            let photoRect = CGRect(x: sideMargin, y: topMargin, width: photoW, height: photoH)

            // Glossy inner recess shadow
            UIColor(white: 0.0, alpha: 0.12).setFill()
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

            // Rich dark celluloid film base
            UIColor(red: 0.055, green: 0.052, blue: 0.050, alpha: 1.0).setFill()
            cgCtx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

            let photoRect = CGRect(x: sideStrip, y: topBottomGap, width: photoW, height: photoH)
            photo.draw(in: photoRect)

            // Subtle dark rounded inner mask frame
            UIColor(white: 0.0, alpha: 0.4).setStroke()
            cgCtx.setLineWidth(3)
            cgCtx.stroke(photoRect)

            // Draw classic 35mm rectangular rounded sprocket perforations along left & right edges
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

            // Classic glowing orange DX film markings rotated vertically on film rebate
            let num = max(1, (frameNumber % 36) + 1)
            let rebateColor = UIColor(red: 0.98, green: 0.58, blue: 0.20, alpha: 0.85)
            let rebateFont = UIFont.monospacedSystemFont(ofSize: max(18, sideStrip * 0.17), weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: rebateFont,
                .foregroundColor: rebateColor,
                .kern: 1.5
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
