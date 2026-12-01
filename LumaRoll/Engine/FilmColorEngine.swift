import UIKit
import CoreImage
import Metal

final class FilmColorEngine {
    static let shared = FilmColorEngine()

    let mtlDevice: MTLDevice?
    let ciContext: CIContext
    private let colorSpace = CGColorSpaceCreateDeviceRGB()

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

    // MARK: - Live GPU Viewfinder Pipeline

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

    func developPhoto(_ rawImage: UIImage, options: FilmRenderOptions) -> UIImage {
        let normalized = rawImage.normalizedUpOrientation().resizedToMaxDimension(2400)
        let targetAspect: CGFloat = options.profile.recipe.isInstantFrame
            ? (4.0 / 5.0)
            : options.aspectRatio.portraitWidthToHeight

        let cropped = normalized.croppedToAspect(targetWidthToHeight: targetAspect)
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

        var resultImage = UIImage(cgImage: cgOutput, scale: 1.0, orientation: .up)

        if options.profile.recipe.isInstantFrame {
            resultImage = renderInstantPolaroidFrame(
                around: resultImage,
                dateStamp: options.dateStamp,
                date: options.captureDate
            )
        } else if let stampText = options.dateStamp.formattedText(for: options.captureDate) {
            resultImage = renderQuartzDateStamp(onto: resultImage, text: stampText)
        }

        return resultImage
    }

    // MARK: - Double Exposure Development

    func developDoubleExposure(
        first rawFirst: UIImage,
        second rawSecond: UIImage,
        options: FilmRenderOptions
    ) -> UIImage {
        let targetAspect: CGFloat = options.profile.recipe.isInstantFrame
            ? (4.0 / 5.0)
            : options.aspectRatio.portraitWidthToHeight

        let firstCropped = rawFirst.normalizedUpOrientation()
            .resizedToMaxDimension(2200)
            .croppedToAspect(targetWidthToHeight: targetAspect)
        let secondCropped = rawSecond.normalizedUpOrientation()
            .resizedToMaxDimension(2200)
            .croppedToAspect(targetWidthToHeight: targetAspect)

        let canvasSize = firstCropped.size
        let secondMatched = secondCropped.resizedToExactSize(canvasSize)

        guard let ciFirst = CIImage(image: firstCropped),
              let ciSecond = CIImage(image: secondMatched) else {
            return developPhoto(rawSecond, options: options)
        }

        // Attenuate both exposures slightly to simulate real split film exposure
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

        var resultImage = UIImage(cgImage: cgOutput, scale: 1.0, orientation: .up)

        if options.profile.recipe.isInstantFrame {
            resultImage = renderInstantPolaroidFrame(
                around: resultImage,
                dateStamp: options.dateStamp,
                date: options.captureDate
            )
        } else if let stampText = options.dateStamp.formattedText(for: options.captureDate) {
            resultImage = renderQuartzDateStamp(onto: resultImage, text: stampText)
        }

        return resultImage
    }

    // MARK: - Half-Frame 35mm Diptych Development

    func developHalfFrame(
        left rawLeft: UIImage,
        right rawRight: UIImage,
        options: FilmRenderOptions,
        frameNumber: Int
    ) -> UIImage {
        // Each half-frame is vertical 2:3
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

        let outerBorderX: CGFloat = 54
        let outerBorderY: CGFloat = 112
        let centerDivider: CGFloat = 28
        let canvasW = outerBorderX * 2 + frameW * 2 + centerDivider
        let canvasH = outerBorderY * 2 + frameH

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: canvasW, height: canvasH), format: format)

        var composite = renderer.image { ctx in
            let cgCtx = ctx.cgContext

            // Rich film-base matte charcoal background
            UIColor(red: 0.065, green: 0.065, blue: 0.072, alpha: 1.0).setFill()
            cgCtx.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))

            // Draw left & right half frames
            let leftRect = CGRect(x: outerBorderX, y: outerBorderY, width: frameW, height: frameH)
            let rightRect = CGRect(x: outerBorderX + frameW + centerDivider, y: outerBorderY, width: frameW, height: frameH)

            leftDeveloped.draw(in: leftRect)
            rightDeveloped.draw(in: rightRect)

            // Subtle warm film edge rebate markings along top and bottom border
            let rebateColor = UIColor(red: 0.95, green: 0.56, blue: 0.24, alpha: 0.80)
            let rebateFont = UIFont.monospacedSystemFont(ofSize: 28, weight: .bold)
            let rebateAttrs: [NSAttributedString.Key: Any] = [
                .font: rebateFont,
                .foregroundColor: rebateColor
            ]

            let numA = max(1, (frameNumber % 36) + 1)
            let topLeftMark = "LUMA 400   HALF-FRAME"
            let topRightMark = String(format: "◀ %02dA      %02d ▶", numA, numA)
            let bottomLeftMark = String(format: "%02dA", numA)
            let bottomRightMark = "DX 400-36   35MM"

            (topLeftMark as NSString).draw(at: CGPoint(x: outerBorderX + 10, y: 38), withAttributes: rebateAttrs)
            (topRightMark as NSString).draw(at: CGPoint(x: rightRect.minX + 10, y: 38), withAttributes: rebateAttrs)
            (bottomLeftMark as NSString).draw(at: CGPoint(x: leftRect.midX - 30, y: canvasH - 72), withAttributes: rebateAttrs)
            (bottomRightMark as NSString).draw(at: CGPoint(x: rightRect.maxX - 310, y: canvasH - 72), withAttributes: rebateAttrs)
        }

        if let stampText = options.dateStamp.formattedText(for: options.captureDate) {
            composite = renderQuartzDateStamp(onto: composite, text: stampText, rightInsetRatio: 0.045, bottomInsetRatio: 0.085)
        }

        return composite
    }

    // MARK: - Core Film Filter Pipeline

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

        let recipe = profile.recipe
        var current = input

        // 1. White Balance / Color Temperature & Tint
        if !recipe.isMonochrome, let tempFilter = CIFilter(name: "CITemperatureAndTint") {
            tempFilter.setValue(current, forKey: kCIInputImageKey)
            tempFilter.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            tempFilter.setValue(CIVector(x: recipe.temperature, y: recipe.tint), forKey: "inputTargetNeutral")
            if let out = tempFilter.outputImage {
                current = out
            }
        }

        // 2. Color Controls (Saturation, Contrast, Brightness)
        if let controls = CIFilter(name: "CIColorControls") {
            controls.setValue(current, forKey: kCIInputImageKey)
            controls.setValue(recipe.isMonochrome ? 0.0 : recipe.saturation, forKey: kCIInputSaturationKey)
            controls.setValue(recipe.contrast, forKey: kCIInputContrastKey)
            controls.setValue(recipe.brightness, forKey: kCIInputBrightnessKey)
            if let out = controls.outputImage {
                current = out
            }
        }

        // 3. Film S-Curve & Faded Matte Black Point
        if let toneCurve = CIFilter(name: "CIToneCurve") {
            toneCurve.setValue(current, forKey: kCIInputImageKey)
            toneCurve.setValue(CIVector(x: 0.0, y: recipe.curveBlack), forKey: "inputPoint0")
            toneCurve.setValue(CIVector(x: 0.25, y: recipe.curveShadow), forKey: "inputPoint1")
            toneCurve.setValue(CIVector(x: 0.50, y: recipe.curveMid), forKey: "inputPoint2")
            toneCurve.setValue(CIVector(x: 0.75, y: recipe.curveHighlight), forKey: "inputPoint3")
            toneCurve.setValue(CIVector(x: 1.0, y: recipe.curveWhite), forKey: "inputPoint4")
            if let out = toneCurve.outputImage {
                current = out
            }
        }

        // 4. Film Color Matrix (Channel Gains + Shadow Color Cast)
        if !recipe.isMonochrome, let matrix = CIFilter(name: "CIColorMatrix") {
            matrix.setValue(current, forKey: kCIInputImageKey)
            matrix.setValue(CIVector(x: recipe.redGain, y: 0, z: 0, w: 0), forKey: "inputRVector")
            matrix.setValue(CIVector(x: 0, y: recipe.greenGain, z: 0, w: 0), forKey: "inputGVector")
            matrix.setValue(CIVector(x: 0, y: 0, z: recipe.blueGain, w: 0), forKey: "inputBVector")
            matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
            matrix.setValue(CIVector(x: recipe.redBias, y: recipe.greenBias, z: recipe.blueBias, w: 0), forKey: "inputBiasVector")
            if let out = matrix.outputImage {
                current = out
            }
        }

        // 5. Soft Highlight Bloom
        if recipe.bloomAmount > 0.01, let bloom = CIFilter(name: "CIBloom") {
            let radius = max(4.0, min(extent.width, extent.height) * (isLivePreview ? 0.012 : 0.016))
            bloom.setValue(current, forKey: kCIInputImageKey)
            bloom.setValue(radius, forKey: kCIInputRadiusKey)
            bloom.setValue(recipe.bloomAmount * (isLivePreview ? 0.85 : 1.0), forKey: kCIInputIntensityKey)
            if let out = bloom.outputImage {
                current = out.cropped(to: extent)
            }
        }

        // 6. Authentic Film Halation (warm crimson-orange bleed around intense highlights, iconic on 800T / CPM35)
        if recipe.halationAmount > 0.05 && !recipe.isMonochrome {
            current = applyHalation(
                to: current,
                extent: extent,
                amount: recipe.halationAmount * (isLivePreview ? 0.8 : 1.0),
                isLivePreview: isLivePreview
            )
        }

        // 7. Procedural Organic Film Grain
        let effectiveGrain = min(0.45, recipe.grainAmount * grainMultiplier)
        if effectiveGrain > 0.01 {
            current = applyFilmGrain(
                to: current,
                extent: extent,
                amount: isLivePreview ? effectiveGrain * 0.72 : effectiveGrain,
                isLivePreview: isLivePreview
            )
        }

        // 8. Optical Lens Vignette
        if recipe.vignetteIntensity > 0.01, let vignette = CIFilter(name: "CIVignette") {
            vignette.setValue(current, forKey: kCIInputImageKey)
            vignette.setValue(recipe.vignetteIntensity, forKey: kCIInputIntensityKey)
            vignette.setValue(recipe.vignetteRadius, forKey: kCIInputRadiusKey)
            if let out = vignette.outputImage {
                current = out.cropped(to: extent)
            }
        }

        // 9. Procedural Warm Film Light Leak
        if lightLeakEnabled {
            current = applyLightLeak(
                to: current,
                extent: extent,
                seed: lightLeakSeed,
                intensity: isLivePreview ? 0.45 : 0.72
            )
        }

        return current.cropped(to: extent)
    }

    private func applyHalation(to image: CIImage, extent: CGRect, amount: CGFloat, isLivePreview: Bool) -> CIImage {
        // Extract only bright highlights (> 0.72) and tint warm red-orange
        guard let thresholdMatrix = CIFilter(name: "CIColorMatrix"),
              let clamp = CIFilter(name: "CIColorClamp"),
              let screen = CIFilter(name: "CIScreenBlendMode") else {
            return image
        }

        // Push shadows below 0, amplify highlights into warm crimson/orange channel
        let scale: CGFloat = 3.2 * amount
        thresholdMatrix.setValue(image, forKey: kCIInputImageKey)
        thresholdMatrix.setValue(CIVector(x: scale, y: 0, z: 0, w: 0), forKey: "inputRVector")
        thresholdMatrix.setValue(CIVector(x: 0, y: scale * 0.36, z: 0, w: 0), forKey: "inputGVector")
        thresholdMatrix.setValue(CIVector(x: 0, y: 0, z: scale * 0.08, w: 0), forKey: "inputBVector")
        thresholdMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        thresholdMatrix.setValue(
            CIVector(x: -0.74 * scale, y: -0.78 * scale * 0.36, z: -0.82 * scale * 0.08, w: 0),
            forKey: "inputBiasVector"
        )

        guard let hot = thresholdMatrix.outputImage else { return image }

        clamp.setValue(hot, forKey: kCIInputImageKey)
        clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
        clamp.setValue(CIVector(x: 0.75, y: 0.32, z: 0.12, w: 1), forKey: "inputMaxComponents")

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

    private func applyFilmGrain(to image: CIImage, extent: CGRect, amount: CGFloat, isLivePreview: Bool) -> CIImage {
        guard let noiseGen = CIFilter(name: "CIRandomGenerator"),
              let noiseRaw = noiseGen.outputImage,
              let monoNoise = CIFilter(name: "CIColorMatrix"),
              let softLight = CIFilter(name: "CISoftLightBlendMode") else {
            return image
        }

        // Slightly scale grain on full-res images so it reads as authentic 35mm halide grain rather than sub-pixel dust
        let grainScale: CGFloat = isLivePreview ? 1.15 : max(1.2, min(extent.width, extent.height) / 900.0)
        let scaledNoise = noiseRaw.transformed(by: CGAffineTransform(scaleX: grainScale, y: grainScale))

        // Convert RGB noise to neutral monochrome centered around 0.5 with subtle opacity
        let lum: CGFloat = 0.33
        monoNoise.setValue(scaledNoise, forKey: kCIInputImageKey)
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
            // Classic left-edge warm amber/crimson flare
            primaryCenter = CGPoint(x: extent.minX + w * 0.04, y: extent.minY + h * 0.58)
            secondaryCenter = CGPoint(x: extent.minX + w * 0.14, y: extent.minY + h * 0.28)
        case 1:
            // Top-right golden leak sweeping down
            primaryCenter = CGPoint(x: extent.maxX - w * 0.05, y: extent.maxY - h * 0.18)
            secondaryCenter = CGPoint(x: extent.maxX - w * 0.12, y: extent.maxY - h * 0.45)
        case 2:
            // Bottom-left glowing ruby/orange bleed
            primaryCenter = CGPoint(x: extent.minX + w * 0.12, y: extent.minY + h * 0.10)
            secondaryCenter = CGPoint(x: extent.minX + w * 0.35, y: extent.minY + h * 0.04)
        default:
            // Right-edge cinema orange band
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
            radial1.setValue(CIColor(red: 1.0, green: 0.30, blue: 0.08, alpha: intensity * 0.75), forKey: "inputColor0")
            radial1.setValue(CIColor(red: 1.0, green: 0.30, blue: 0.08, alpha: 0.0), forKey: "inputColor1")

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
            radial2.setValue(CIColor(red: 1.0, green: 0.68, blue: 0.22, alpha: intensity * 0.52), forKey: "inputColor0")
            radial2.setValue(CIColor(red: 1.0, green: 0.68, blue: 0.22, alpha: 0.0), forKey: "inputColor1")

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

            // Outer glowing red-orange quartz burn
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

            // Crisp warm amber-orange inner core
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

    // MARK: - Instant Polaroid Paper Border

    private func renderInstantPolaroidFrame(
        around photo: UIImage,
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

            // Warm off-white archival instant photo paper
            let paperColor = UIColor(red: 0.962, green: 0.950, blue: 0.925, alpha: 1.0)
            paperColor.setFill()
            cgCtx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

            // Subtle warm gradient sheen across the paper surface
            let gradColors = [
                UIColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 0.55).cgColor,
                UIColor(red: 0.92, green: 0.90, blue: 0.86, alpha: 0.55).cgColor
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: [0.0, 1.0]) {
                cgCtx.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: totalW, y: totalH),
                    options: []
                )
            }

            let photoRect = CGRect(x: sideMargin, y: topMargin, width: photoW, height: photoH)

            // Recessed subtle border around the glossy emulsion window
            UIColor(white: 0.0, alpha: 0.14).setFill()
            cgCtx.fill(photoRect.insetBy(dx: -3, dy: -3))

            photo.draw(in: photoRect)

            // Delicate inner bezel line
            UIColor(white: 0.0, alpha: 0.18).setStroke()
            cgCtx.setLineWidth(2.5)
            cgCtx.stroke(photoRect)

            // Vintage embossed stamp & date caption on the lower white chin
            let captionFont = UIFont.monospacedSystemFont(ofSize: max(22, photoW * 0.032), weight: .medium)
            let captionColor = UIColor(red: 0.34, green: 0.32, blue: 0.30, alpha: 0.72)

            let brandAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: max(20, photoW * 0.025), weight: .semibold),
                .foregroundColor: UIColor(red: 0.48, green: 0.46, blue: 0.43, alpha: 0.48),
                .kern: 3.0
            ]
            ("INST C  •  LUMAROLL" as NSString).draw(
                at: CGPoint(x: sideMargin + 4, y: totalH - bottomMargin * 0.56),
                withAttributes: brandAttrs
            )

            if let stampText = dateStamp.formattedText(for: date) {
                let dateAttrs: [NSAttributedString.Key: Any] = [
                    .font: captionFont,
                    .foregroundColor: captionColor,
                    .kern: 1.5
                ]
                let nsDate = stampText as NSString
                let dateSize = nsDate.size(withAttributes: dateAttrs)
                nsDate.draw(
                    at: CGPoint(
                        x: totalW - sideMargin - dateSize.width - 4,
                        y: totalH - bottomMargin * 0.58
                    ),
                    withAttributes: dateAttrs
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
