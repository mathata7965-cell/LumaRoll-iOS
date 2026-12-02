import Foundation

/// Synthesizes cached 32x32x32 sRGB 3D Color Lookup Tables (LUTs) for CoreImage's
/// `CIColorCubeWithColorSpace` filter. Models per-band HSL film dye sculpting,
/// 3-way split toning, filmic D-log-E S-curve, highlight roll-off, and B&W filter mixing.
final class FilmLUTGenerator {
    static let shared = FilmLUTGenerator()
    static let cubeDimension: Int = 32

    private let lock = NSLock()
    private var cache: [String: Data] = [:]

    private init() {}

    func cubeData(for profile: CameraProfile) -> Data {
        lock.lock()
        if let existing = cache[profile.id] {
            lock.unlock()
            return existing
        }
        lock.unlock()

        let built = buildCubeData(spec: profile.lutSpec)

        lock.lock()
        cache[profile.id] = built
        lock.unlock()
        return built
    }

    private func buildCubeData(spec: FilmColorLUTSpec) -> Data {
        let size = Self.cubeDimension
        let maxIdx = Float(size - 1)
        var floats = [Float](repeating: 0, count: size * size * size * 4)

        let exposureGain = powf(2.0, spec.exposureEV)
        let wbR: Float = 1.0 + spec.warmth * 0.65 + spec.tint * 0.22
        let wbG: Float = 1.0 - spec.tint * 0.42
        let wbB: Float = 1.0 - spec.warmth * 0.72 + spec.tint * 0.22

        var offset = 0
        // CoreImage CIColorCube memory order: Blue slowest, Green middle, Red fastest
        for bIdx in 0..<size {
            let bIn = Float(bIdx) / maxIdx
            for gIdx in 0..<size {
                let gIn = Float(gIdx) / maxIdx
                for rIdx in 0..<size {
                    let rIn = Float(rIdx) / maxIdx

                    // 1. Exposure & Analog White Balance
                    var r = clamp01(rIn * exposureGain * wbR)
                    var g = clamp01(gIn * exposureGain * wbG)
                    var b = clamp01(bIn * exposureGain * wbB)

                    if spec.isMonochrome {
                        // Panchromatic B&W optical filter channel mix (yellow/orange contrast filter feel)
                        var lum = clamp01(r * spec.monoRedWeight + g * spec.monoGreenWeight + b * spec.monoBlueWeight)
                        lum = applyFilmicCurve(lum, spec: spec)

                        let shadowW = (1.0 - lum) * (1.0 - lum)
                        let highlightW = lum * lum
                        r = clamp01(lum + spec.shadowR * shadowW + spec.highlightR * highlightW)
                        g = clamp01(lum + spec.shadowG * shadowW + spec.highlightG * highlightW)
                        b = clamp01(lum + spec.shadowB * shadowW + spec.highlightB * highlightW)
                    } else {
                        // 2. Subtle analog dye cross-talk (organic richness vs clinical digital RGB)
                        let rMix = clamp01(r * 0.96 + g * 0.045 - b * 0.005)
                        let gMix = clamp01(r * 0.015 + g * 0.97 + b * 0.015)
                        let bMix = clamp01(-r * 0.008 + g * 0.032 + b * 0.976)
                        r = rMix
                        g = gMix
                        b = bMix

                        // 3. 6-Band Selective HSL Film Dye Sculpting
                        (r, g, b) = applySelectiveHSL(r: r, g: g, b: b, spec: spec)

                        // 4. Global Saturation Adjustment
                        if abs(spec.saturation - 1.0) > 0.001 {
                            let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
                            r = clamp01(luma + (r - luma) * spec.saturation)
                            g = clamp01(luma + (g - luma) * spec.saturation)
                            b = clamp01(luma + (b - luma) * spec.saturation)
                        }

                        // 5. Filmic D-Log-E S-Curve + Soft Highlight Roll-off + Matte Black Lift
                        r = applyFilmicCurve(r, spec: spec)
                        g = applyFilmicCurve(g, spec: spec)
                        b = applyFilmicCurve(b, spec: spec)

                        // 6. 3-Way Split Toning (Shadow Color Cast vs Highlight Warmth/Coolness)
                        let luma = clamp01(0.2126 * r + 0.7152 * g + 0.0722 * b)
                        let shadowW = (1.0 - luma) * (1.0 - luma)
                        let highlightW = luma * luma

                        r = clamp01(r + spec.shadowR * shadowW + spec.highlightR * highlightW)
                        g = clamp01(g + spec.shadowG * shadowW + spec.highlightG * highlightW)
                        b = clamp01(b + spec.shadowB * shadowW + spec.highlightB * highlightW)
                    }

                    floats[offset] = r
                    floats[offset + 1] = g
                    floats[offset + 2] = b
                    floats[offset + 3] = 1.0
                    offset += 4
                }
            }
        }

        return floats.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    // MARK: - Filmic Tone Curve

    @inline(__always)
    private func applyFilmicCurve(_ x: Float, spec: FilmColorLUTSpec) -> Float {
        // Midtone gamma lift/drop
        var v = powf(clamp01(x), 1.0 / max(0.5, spec.midtoneGamma))

        // Filmic smooth S-curve contrast centered around 0.48
        let c = spec.contrast
        if abs(c - 1.0) > 0.001 {
            // Blend gentle linear contrast with smoothstep S-curve so extremes never clip harshly
            let smooth = v * v * (3.0 - 2.0 * v)
            let sBlend = clamp01((c - 1.0) * 0.78)
            if c > 1.0 {
                v = v * (1.0 - sBlend) + smooth * sBlend
                let extra = max(0.0, c - 1.20)
                if extra > 0 {
                    v = clamp01((v - 0.5) * (1.0 + extra * 0.9) + 0.5)
                }
            } else {
                v = clamp01((v - 0.5) * c + 0.5)
            }
        }

        // Authentic analog shadow toe compression (smooth roll into matte floor without harsh clipping)
        if v < 0.24 {
            let t = v / 0.24
            let toe = t * t * (0.65 + 0.35 * t)
            v = v * 0.72 + (toe * 0.24) * 0.28
        }

        // Creamy highlight shoulder roll-off above 0.66 (prevents harsh digital white clipping)
        if spec.highlightRoll > 0.001 && v > 0.66 {
            let t = (v - 0.66) / 0.34
            let compressed = t - spec.highlightRoll * 0.48 * t * t
            v = 0.66 + compressed * 0.34
        }

        // Analog matte black floor lift (smooth fade in deep shadows)
        let lift = spec.blackLift
        let whiteCap: Float = 1.0 - spec.highlightRoll * 0.10
        v = lift + clamp01(v) * (whiteCap - lift)

        return clamp01(v)
    }

    // MARK: - 6-Band Selective HSL Sculpting

    @inline(__always)
    private func applySelectiveHSL(r: Float, g: Float, b: Float, spec: FilmColorLUTSpec) -> (Float, Float, Float) {
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC
        if delta < 0.0005 {
            return (r, g, b)
        }

        let l = (maxC + minC) * 0.5
        let s = l > 0.5 ? delta / max(0.0001, 2.0 - maxC - minC) : delta / max(0.0001, maxC + minC)

        var hDeg: Float
        if maxC == r {
            hDeg = 60.0 * (((g - b) / delta).truncatingRemainder(dividingBy: 6.0))
        } else if maxC == g {
            hDeg = 60.0 * (((b - r) / delta) + 2.0)
        } else {
            hDeg = 60.0 * (((r - g) / delta) + 4.0)
        }
        if hDeg < 0 { hDeg += 360.0 }

        // Smooth raised-cosine weights across 6 primary hue bands (0, 60, 120, 180, 240, 300)
        let wR = hueBandWeight(hDeg, center: 0.0)
        let wY = hueBandWeight(hDeg, center: 60.0)
        let wG = hueBandWeight(hDeg, center: 120.0)
        let wC = hueBandWeight(hDeg, center: 180.0)
        let wB = hueBandWeight(hDeg, center: 240.0)
        let wM = hueBandWeight(hDeg, center: 300.0)

        let hueShift = wR * spec.reds.hueShift + wY * spec.yellows.hueShift + wG * spec.greens.hueShift
            + wC * spec.cyans.hueShift + wB * spec.blues.hueShift + wM * spec.magentas.hueShift

        let satScale = wR * spec.reds.satScale + wY * spec.yellows.satScale + wG * spec.greens.satScale
            + wC * spec.cyans.satScale + wB * spec.blues.satScale + wM * spec.magentas.satScale

        let lumShift = wR * spec.reds.lumShift + wY * spec.yellows.lumShift + wG * spec.greens.lumShift
            + wC * spec.cyans.lumShift + wB * spec.blues.lumShift + wM * spec.magentas.lumShift

        // Attenuate hue/lum sculpting on near-neutral greys so white balance stays clean
        let chromaGate = clamp01(s * 2.5)
        var newH = (hDeg + hueShift * chromaGate).truncatingRemainder(dividingBy: 360.0)
        if newH < 0 { newH += 360.0 }

        let newS = clamp01(s * (1.0 + (satScale - 1.0) * chromaGate))
        let newL = clamp01(l + lumShift * chromaGate * (1.0 - abs(2.0 * l - 1.0)))

        return hslToRGB(hDeg: newH, s: newS, l: newL)
    }

    @inline(__always)
    private func hueBandWeight(_ hue: Float, center: Float) -> Float {
        var diff = abs(hue - center)
        if diff > 180.0 { diff = 360.0 - diff }
        if diff >= 60.0 { return 0.0 }
        let t = diff / 60.0
        return 0.5 * (1.0 + cosf(t * Float.pi))
    }

    @inline(__always)
    private func hslToRGB(hDeg: Float, s: Float, l: Float) -> (Float, Float, Float) {
        let c = (1.0 - abs(2.0 * l - 1.0)) * s
        let hPrime = hDeg / 60.0
        let x = c * (1.0 - abs(hPrime.truncatingRemainder(dividingBy: 2.0) - 1.0))
        let m = l - c * 0.5

        let r1: Float
        let g1: Float
        let b1: Float
        if hPrime < 1.0 {
            (r1, g1, b1) = (c, x, 0)
        } else if hPrime < 2.0 {
            (r1, g1, b1) = (x, c, 0)
        } else if hPrime < 3.0 {
            (r1, g1, b1) = (0, c, x)
        } else if hPrime < 4.0 {
            (r1, g1, b1) = (0, x, c)
        } else if hPrime < 5.0 {
            (r1, g1, b1) = (x, 0, c)
        } else {
            (r1, g1, b1) = (c, 0, x)
        }
        return (clamp01(r1 + m), clamp01(g1 + m), clamp01(b1 + m))
    }

    @inline(__always)
    private func clamp01(_ v: Float) -> Float {
        if v < 0.0 { return 0.0 }
        if v > 1.0 { return 1.0 }
        return v
    }
}
