import SwiftUI

enum CameraCategory: String, CaseIterable, Identifiable, Codable {
    case all = "全部"
    case favorites = "收藏"
    case negative = "負片"
    case ccd = "CCD"
    case cinema = "電影"
    case special = "特殊"
    case mono = "黑白"

    var id: String { rawValue }
}

enum FilmFrameStyle: String, Codable, Hashable {
    case none
    case instantPolaroid   // INST C classic matte Polaroid
    case instaxMini        // MINI 90 compact vertical glossy Instax card
    case filmSprocket135   // 135 NEGA 35mm sprocket holes + amber edge rebate
    case halfFrameDiptych  // HALF 35 2-shot vertical half-frame strip
    case cinemaAnamorphic  // KINO 239 2.39:1 cinema widescreen letterbox
    case slideMount        // SLIDE 64 35mm cardboard transparency slide mount
}

enum ShutterSoundStyle: String, Codable, Hashable {
    case mechanical35mm
    case instantEject
    case ccdDigital
}

enum CameraBodyStyle: String, Codable, Hashable {
    case classicCompact    // CPM35 / KODAK 200
    case silverRangefinder // CLASSIC U / GR F
    case retroPlastic      // D CLASSIC / 135 NEGA
    case y2kMetallicCCD    // CCD R / D FUNS / S 67 / CPM D
    case cinemaSLR         // FXN R / NTC 16 / EKTAR 100
    case instantBox        // INST C
    case instaxMiniBody    // MINI 90
    case halfFrame35       // HALF 35
    case fisheyeLomo       // FISHEYE
    case matteStreetGR     // GR MONO / ILFORD HP5
    case portraitSLR       // PORTRA 400
}

struct HSLBandAdjustment: Codable, Hashable {
    let hueShift: Float     // degrees: -30 ... +30
    let satScale: Float     // 0.4 ... 1.6
    let lumShift: Float     // -0.15 ... +0.15

    static let neutral = HSLBandAdjustment(hueShift: 0, satScale: 1.0, lumShift: 0)
}

struct FilmColorLUTSpec: Codable, Hashable {
    // Exposure & White Balance
    let exposureEV: Float
    let warmth: Float       // -0.25 (cool) ... +0.25 (warm)
    let tint: Float         // -0.20 (green) ... +0.20 (magenta)

    // Contrast & Filmic Tone Curve
    let contrast: Float     // 0.85 ... 1.45
    let saturation: Float   // 0.0 ... 1.35
    let blackLift: Float    // 0.0 ... 0.11 (faded matte shadow floor)
    let highlightRoll: Float // 0.0 ... 0.35 (soft creamy film highlight compression)
    let midtoneGamma: Float // 0.85 ... 1.15

    // 3-Way Split Toning (RGB offsets in -0.18 ... +0.18)
    let shadowR: Float
    let shadowG: Float
    let shadowB: Float
    let highlightR: Float
    let highlightG: Float
    let highlightB: Float

    // 6-Band Selective HSL Sculpting
    let reds: HSLBandAdjustment
    let yellows: HSLBandAdjustment
    let greens: HSLBandAdjustment
    let cyans: HSLBandAdjustment
    let blues: HSLBandAdjustment
    let magentas: HSLBandAdjustment

    // Optical & Emulsion Physics
    let grainAmount: CGFloat
    let grainSize: CGFloat          // 0.45 (fine) ... 1.15 (gritty 16mm/400)
    let vignetteIntensity: CGFloat
    let vignetteRadius: CGFloat
    let halationAmount: CGFloat     // warm red-orange highlight bleed
    let bloomAmount: CGFloat        // black-mist soft glow
    let chromaticAberration: CGFloat // 0.0 ... 1.0 (subtle optical edge fringe)
    let isFisheye: Bool
    let isMonochrome: Bool
    let monoRedWeight: Float
    let monoGreenWeight: Float
    let monoBlueWeight: Float
    let frameStyle: FilmFrameStyle
    let defaultLightLeak: Bool
}

struct CameraProfile: Identifiable, Hashable, Codable {
    let id: String
    let code: String
    let name: String
    let subtitle: String
    let category: CameraCategory
    let filmFormat: String
    let eraTag: String
    let isoLabel: String
    let description: String
    let bodyStyle: CameraBodyStyle
    let accentHex: UInt32
    let swatchHexes: [UInt32] // 3 palette dots shown on camera card
    let lutSpec: FilmColorLUTSpec

    var accentColor: Color { Color(hex: accentHex) }
    var isHalfFrame: Bool { lutSpec.frameStyle == .halfFrameDiptych }
    var isInstantFrame: Bool {
        lutSpec.frameStyle == .instantPolaroid || lutSpec.frameStyle == .instaxMini
    }
    var isFisheye: Bool { lutSpec.isFisheye }
    var locksAspectRatio: Bool {
        isHalfFrame || isInstantFrame || isFisheye || lutSpec.frameStyle == .cinemaAnamorphic
    }
    var shutterSoundStyle: ShutterSoundStyle {
        switch bodyStyle {
        case .instantBox, .instaxMiniBody:
            return .instantEject
        case .y2kMetallicCCD:
            return .ccdDigital
        default:
            return .mechanical35mm
        }
    }

    static let allCameras: [CameraProfile] = [
        // MARK: - 1. 經典負片 (6)
        CameraProfile(
            id: "cpm35",
            code: "CPM35",
            name: "CPM 35",
            subtitle: "經典暖陽柯達負片",
            category: .negative,
            filmFormat: "35mm Color",
            eraTag: "1994",
            isoLabel: "ISO 400",
            description: "Dazz 最受歡迎的百搭日常負片，微暖琥珀高光、自然紅潤膚色、微降飽和的復古橄欖綠，人像與黃昏皆出片。",
            bodyStyle: .classicCompact,
            accentHex: 0xFF7A2F,
            swatchHexes: [0x2C241E, 0xD98B4C, 0xF5D6A8],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.06, warmth: 0.09, tint: 0.015,
                contrast: 1.12, saturation: 1.06, blackLift: 0.042, highlightRoll: 0.20, midtoneGamma: 1.03,
                shadowR: 0.024, shadowG: 0.015, shadowB: -0.010,
                highlightR: 0.045, highlightG: 0.022, highlightB: -0.026,
                reds: HSLBandAdjustment(hueShift: 4, satScale: 1.06, lumShift: 0.02),
                yellows: HSLBandAdjustment(hueShift: -7, satScale: 1.10, lumShift: 0.02),
                greens: HSLBandAdjustment(hueShift: -14, satScale: 0.78, lumShift: -0.02),
                cyans: HSLBandAdjustment(hueShift: -8, satScale: 0.92, lumShift: 0.0),
                blues: HSLBandAdjustment(hueShift: -10, satScale: 0.90, lumShift: -0.03),
                magentas: HSLBandAdjustment(hueShift: -4, satScale: 0.92, lumShift: 0.0),
                grainAmount: 0.17, grainSize: 0.65, vignetteIntensity: 0.84, vignetteRadius: 1.36,
                halationAmount: 0.30, bloomAmount: 0.18, chromaticAberration: 0.18,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "classic_u",
            code: "CLASSIC U",
            name: "Classic U",
            subtitle: "日系清透青綠膠片",
            category: .negative,
            filmFormat: "35mm Fuji",
            eraTag: "1998",
            isoLabel: "ISO 200",
            description: "致敬富士日系底片，暗部隱約浮現清透青翠綠意，高光乾淨奶油白，膚色白皙通透，海邊與晴天街景首選。",
            bodyStyle: .silverRangefinder,
            accentHex: 0x35BE91,
            swatchHexes: [0x1C302B, 0x5FBFA1, 0xE6F2EB],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.10, warmth: -0.045, tint: -0.055,
                contrast: 1.06, saturation: 0.98, blackLift: 0.052, highlightRoll: 0.24, midtoneGamma: 1.05,
                shadowR: -0.018, shadowG: 0.036, shadowB: 0.026,
                highlightR: 0.016, highlightG: 0.014, highlightB: -0.008,
                reds: HSLBandAdjustment(hueShift: 3, satScale: 0.94, lumShift: 0.03),
                yellows: HSLBandAdjustment(hueShift: 6, satScale: 0.88, lumShift: 0.03),
                greens: HSLBandAdjustment(hueShift: 12, satScale: 0.92, lumShift: 0.02),
                cyans: HSLBandAdjustment(hueShift: 6, satScale: 1.08, lumShift: 0.02),
                blues: HSLBandAdjustment(hueShift: -12, satScale: 0.95, lumShift: 0.02),
                magentas: HSLBandAdjustment(hueShift: 4, satScale: 0.86, lumShift: 0.0),
                grainAmount: 0.13, grainSize: 0.55, vignetteIntensity: 0.55, vignetteRadius: 1.48,
                halationAmount: 0.08, bloomAmount: 0.18, chromaticAberration: 0.08,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "gr_f",
            code: "GR F",
            name: "GR Classic Neg",
            subtitle: "經典負片清冷敘事",
            category: .negative,
            filmFormat: "Classic Neg",
            eraTag: "NC400",
            isoLabel: "ISO 400",
            description: "極受攝影師追捧的 Classic Negative 調色：高反差陰影、青灰天空、深沉櫻桃紅與克制低飽和綠葉，自帶電影故事感。",
            bodyStyle: .silverRangefinder,
            accentHex: 0xC95944,
            swatchHexes: [0x1A2528, 0x8F4D3F, 0xD7C8B8],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.0, warmth: 0.01, tint: -0.02,
                contrast: 1.26, saturation: 0.92, blackLift: 0.036, highlightRoll: 0.28, midtoneGamma: 0.98,
                shadowR: -0.018, shadowG: 0.022, shadowB: 0.030,
                highlightR: 0.040, highlightG: 0.016, highlightB: -0.024,
                reds: HSLBandAdjustment(hueShift: -8, satScale: 1.16, lumShift: -0.03),
                yellows: HSLBandAdjustment(hueShift: -12, satScale: 0.86, lumShift: 0.0),
                greens: HSLBandAdjustment(hueShift: -18, satScale: 0.64, lumShift: -0.05),
                cyans: HSLBandAdjustment(hueShift: -10, satScale: 0.82, lumShift: -0.03),
                blues: HSLBandAdjustment(hueShift: -16, satScale: 0.78, lumShift: -0.06),
                magentas: HSLBandAdjustment(hueShift: -8, satScale: 0.88, lumShift: -0.02),
                grainAmount: 0.18, grainSize: 0.68, vignetteIntensity: 1.00, vignetteRadius: 1.30,
                halationAmount: 0.18, bloomAmount: 0.12, chromaticAberration: 0.14,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "portra_400",
            code: "PORTRA",
            name: "Portra 400",
            subtitle: "溫柔奶油人像負片",
            category: .negative,
            filmFormat: "120 Portrait",
            eraTag: "P400",
            isoLabel: "ISO 400",
            description: "傳奇人像膠捲調色：柔滑奶油肌理、極寬容柔和暗部與微暖粉金高光，拍人像、咖啡廳與柔和逆光幾乎零失手。",
            bodyStyle: .portraitSLR,
            accentHex: 0xF0A978,
            swatchHexes: [0x382F2A, 0xDFAD88, 0xFAF0E4],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.14, warmth: 0.075, tint: 0.025,
                contrast: 0.98, saturation: 0.96, blackLift: 0.062, highlightRoll: 0.30, midtoneGamma: 1.07,
                shadowR: 0.020, shadowG: 0.018, shadowB: 0.010,
                highlightR: 0.032, highlightG: 0.022, highlightB: -0.008,
                reds: HSLBandAdjustment(hueShift: 6, satScale: 0.95, lumShift: 0.04),
                yellows: HSLBandAdjustment(hueShift: -5, satScale: 0.94, lumShift: 0.04),
                greens: HSLBandAdjustment(hueShift: -10, satScale: 0.76, lumShift: 0.01),
                cyans: HSLBandAdjustment(hueShift: -4, satScale: 0.90, lumShift: 0.02),
                blues: HSLBandAdjustment(hueShift: -8, satScale: 0.88, lumShift: 0.02),
                magentas: HSLBandAdjustment(hueShift: 4, satScale: 0.92, lumShift: 0.02),
                grainAmount: 0.10, grainSize: 0.48, vignetteIntensity: 0.48, vignetteRadius: 1.55,
                halationAmount: 0.16, bloomAmount: 0.22, chromaticAberration: 0.05,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "d_classic",
            code: "D CLASSIC",
            name: "D Classic",
            subtitle: "80年代復古傻瓜機",
            category: .negative,
            filmFormat: "Point & Shoot",
            eraTag: "1988",
            isoLabel: "ISO 400",
            description: "80 年代口袋底片機靈魂，深邃暗角、濃郁金棕色調與微漏光驚喜，每一張都像從老相簿翻出的回憶。",
            bodyStyle: .retroPlastic,
            accentHex: 0xE5A93B,
            swatchHexes: [0x2B2116, 0xC98838, 0xF3D496],
            lutSpec: FilmColorLUTSpec(
                exposureEV: -0.02, warmth: 0.14, tint: 0.02,
                contrast: 1.18, saturation: 1.10, blackLift: 0.055, highlightRoll: 0.22, midtoneGamma: 0.99,
                shadowR: 0.038, shadowG: 0.018, shadowB: -0.022,
                highlightR: 0.055, highlightG: 0.028, highlightB: -0.038,
                reds: HSLBandAdjustment(hueShift: 5, satScale: 1.12, lumShift: 0.0),
                yellows: HSLBandAdjustment(hueShift: -10, satScale: 1.18, lumShift: 0.0),
                greens: HSLBandAdjustment(hueShift: -20, satScale: 0.72, lumShift: -0.03),
                cyans: HSLBandAdjustment(hueShift: -12, satScale: 0.80, lumShift: -0.02),
                blues: HSLBandAdjustment(hueShift: -14, satScale: 0.78, lumShift: -0.04),
                magentas: HSLBandAdjustment(hueShift: -6, satScale: 0.90, lumShift: 0.0),
                grainAmount: 0.22, grainSize: 0.78, vignetteIntensity: 1.32, vignetteRadius: 1.18,
                halationAmount: 0.28, bloomAmount: 0.14, chromaticAberration: 0.28,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: true
            )
        ),
        CameraProfile(
            id: "kodak_200",
            code: "GOLD 200",
            name: "Gold 200",
            subtitle: "盛夏金黃陽光負片",
            category: .negative,
            filmFormat: "35mm Gold",
            eraTag: "1996",
            isoLabel: "ISO 200",
            description: "如夏日下午四點的陽光！金黃高光飽滿明亮，藍色天空帶一點青翠復古感，拍晴天旅行、野餐與建築超迷人。",
            bodyStyle: .classicCompact,
            accentHex: 0xF5B82E,
            swatchHexes: [0x262119, 0xE6A92E, 0xFFF0B8],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.08, warmth: 0.125, tint: -0.01,
                contrast: 1.15, saturation: 1.14, blackLift: 0.032, highlightRoll: 0.18, midtoneGamma: 1.04,
                shadowR: 0.015, shadowG: 0.014, shadowB: -0.014,
                highlightR: 0.056, highlightG: 0.038, highlightB: -0.035,
                reds: HSLBandAdjustment(hueShift: 6, satScale: 1.08, lumShift: 0.02),
                yellows: HSLBandAdjustment(hueShift: -6, satScale: 1.24, lumShift: 0.03),
                greens: HSLBandAdjustment(hueShift: -12, satScale: 0.90, lumShift: 0.0),
                cyans: HSLBandAdjustment(hueShift: 4, satScale: 1.06, lumShift: 0.0),
                blues: HSLBandAdjustment(hueShift: -12, satScale: 1.05, lumShift: -0.02),
                magentas: HSLBandAdjustment(hueShift: 0, satScale: 0.94, lumShift: 0.0),
                grainAmount: 0.14, grainSize: 0.58, vignetteIntensity: 0.65, vignetteRadius: 1.42,
                halationAmount: 0.18, bloomAmount: 0.16, chromaticAberration: 0.10,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "fqs_r",
            code: "FQS R",
            name: "Fuji QuickSnap",
            subtitle: "富士一次性經典傻瓜機",
            category: .negative,
            filmFormat: "35mm QuickSnap",
            eraTag: "1997",
            isoLabel: "ISO 400",
            description: "還原富士拋棄式底片機的清新青綠暗部與亮麗草綠，室內搭閃光燈或陰天街拍自帶濃厚 90 年代底片味。",
            bodyStyle: .retroPlastic,
            accentHex: 0x2EC46B,
            swatchHexes: [0x142A20, 0x35B874, 0xF2EAD3],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.05, warmth: -0.03, tint: -0.045,
                contrast: 1.16, saturation: 1.08, blackLift: 0.044, highlightRoll: 0.22, midtoneGamma: 1.03,
                shadowR: -0.018, shadowG: 0.038, shadowB: 0.022,
                highlightR: 0.024, highlightG: 0.022, highlightB: -0.012,
                reds: HSLBandAdjustment(hueShift: 4, satScale: 1.08, lumShift: 0.01),
                yellows: HSLBandAdjustment(hueShift: 4, satScale: 1.04, lumShift: 0.02),
                greens: HSLBandAdjustment(hueShift: 10, satScale: 1.10, lumShift: 0.02),
                cyans: HSLBandAdjustment(hueShift: 6, satScale: 1.12, lumShift: 0.01),
                blues: HSLBandAdjustment(hueShift: -8, satScale: 0.96, lumShift: -0.02),
                magentas: HSLBandAdjustment(hueShift: 2, satScale: 0.92, lumShift: 0.0),
                grainAmount: 0.21, grainSize: 0.74, vignetteIntensity: 0.96, vignetteRadius: 1.28,
                halationAmount: 0.18, bloomAmount: 0.16, chromaticAberration: 0.26,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "dqs",
            code: "DQS",
            name: "DQS Sunset",
            subtitle: "黃金暖棕復古傻瓜",
            category: .negative,
            filmFormat: "35mm Warm",
            eraTag: "1992",
            isoLabel: "ISO 400",
            description: "濃厚暖金琥珀色調搭配爽朗深陰影，比 CPM35 更奔放的日落橘紅渲染，最適合黃昏海邊、夜市與暖光咖啡廳。",
            bodyStyle: .classicCompact,
            accentHex: 0xFF6B35,
            swatchHexes: [0x2B1914, 0xE86A38, 0xFFE0A3],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.04, warmth: 0.16, tint: 0.025,
                contrast: 1.18, saturation: 1.16, blackLift: 0.034, highlightRoll: 0.20, midtoneGamma: 1.02,
                shadowR: 0.032, shadowG: 0.012, shadowB: -0.020,
                highlightR: 0.062, highlightG: 0.030, highlightB: -0.040,
                reds: HSLBandAdjustment(hueShift: 6, satScale: 1.16, lumShift: 0.02),
                yellows: HSLBandAdjustment(hueShift: -10, satScale: 1.22, lumShift: 0.02),
                greens: HSLBandAdjustment(hueShift: -18, satScale: 0.76, lumShift: -0.02),
                cyans: HSLBandAdjustment(hueShift: -10, satScale: 0.86, lumShift: -0.02),
                blues: HSLBandAdjustment(hueShift: -12, satScale: 0.88, lumShift: -0.04),
                magentas: HSLBandAdjustment(hueShift: -4, satScale: 0.96, lumShift: 0.0),
                grainAmount: 0.18, grainSize: 0.70, vignetteIntensity: 1.02, vignetteRadius: 1.26,
                halationAmount: 0.34, bloomAmount: 0.18, chromaticAberration: 0.20,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),

        // MARK: - 2. CCD 數位 (4)
        CameraProfile(
            id: "ccd_r",
            code: "CCD R",
            name: "CCD R",
            subtitle: "2004 千禧冷調卡片機",
            category: .ccd,
            filmFormat: "2004 CCD",
            eraTag: "2004",
            isoLabel: "5MP CCD",
            description: "高度還原 2004 年早期金屬卡片機 CCD 感光元件：微冷藍青暗部、高光柔美綻放、帶點微粉膚色，開閃光燈夜拍超有 Y2K 氛圍。",
            bodyStyle: .y2kMetallicCCD,
            accentHex: 0x58A6FF,
            swatchHexes: [0x192334, 0x62A8F5, 0xE6F1FF],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.08, warmth: -0.095, tint: 0.045,
                contrast: 1.14, saturation: 1.14, blackLift: 0.022, highlightRoll: 0.12, midtoneGamma: 1.04,
                shadowR: -0.015, shadowG: 0.008, shadowB: 0.042,
                highlightR: 0.020, highlightG: 0.005, highlightB: 0.036,
                reds: HSLBandAdjustment(hueShift: -4, satScale: 1.06, lumShift: 0.02),
                yellows: HSLBandAdjustment(hueShift: 4, satScale: 0.96, lumShift: 0.02),
                greens: HSLBandAdjustment(hueShift: 10, satScale: 1.02, lumShift: 0.01),
                cyans: HSLBandAdjustment(hueShift: 6, satScale: 1.18, lumShift: 0.02),
                blues: HSLBandAdjustment(hueShift: -4, satScale: 1.16, lumShift: 0.01),
                magentas: HSLBandAdjustment(hueShift: -4, satScale: 1.10, lumShift: 0.02),
                grainAmount: 0.12, grainSize: 0.50, vignetteIntensity: 0.58, vignetteRadius: 1.46,
                halationAmount: 0.10, bloomAmount: 0.38, chromaticAberration: 0.26,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "d_funs",
            code: "D FUNS",
            name: "D FunS",
            subtitle: "日系甜美柔光 CCD",
            category: .ccd,
            filmFormat: "2006 CCD",
            eraTag: "2006",
            isoLabel: "7MP CCD",
            description: "人氣日系卡片機粉藍空氣感！高光柔焦泛光、膚色粉嫩透亮、陰影輕盈柔和，拍美食、街頭與自拍都像雜誌寫真。",
            bodyStyle: .y2kMetallicCCD,
            accentHex: 0xFF8BB8,
            swatchHexes: [0x262838, 0xF29BBF, 0xF0F6FF],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.16, warmth: -0.055, tint: 0.065,
                contrast: 1.02, saturation: 1.04, blackLift: 0.048, highlightRoll: 0.22, midtoneGamma: 1.09,
                shadowR: 0.008, shadowG: 0.014, shadowB: 0.038,
                highlightR: 0.032, highlightG: 0.014, highlightB: 0.022,
                reds: HSLBandAdjustment(hueShift: -5, satScale: 1.02, lumShift: 0.05),
                yellows: HSLBandAdjustment(hueShift: 4, satScale: 0.88, lumShift: 0.04),
                greens: HSLBandAdjustment(hueShift: 14, satScale: 0.88, lumShift: 0.03),
                cyans: HSLBandAdjustment(hueShift: 4, satScale: 1.12, lumShift: 0.03),
                blues: HSLBandAdjustment(hueShift: -6, satScale: 1.04, lumShift: 0.03),
                magentas: HSLBandAdjustment(hueShift: 4, satScale: 1.12, lumShift: 0.03),
                grainAmount: 0.09, grainSize: 0.45, vignetteIntensity: 0.40, vignetteRadius: 1.56,
                halationAmount: 0.10, bloomAmount: 0.44, chromaticAberration: 0.16,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "s_67",
            code: "S 67",
            name: "S 67 Blue",
            subtitle: "藍調冷清氛圍 CCD",
            category: .ccd,
            filmFormat: "Blue CCD",
            eraTag: "BLUE",
            isoLabel: "ISO 400",
            description: "迷人的冷銀藍調數位發色，特別適合陰雨天、傍晚藍調時刻與都會霓虹，高光微泛冷月光，氛圍感滿分。",
            bodyStyle: .y2kMetallicCCD,
            accentHex: 0x67C7E8,
            swatchHexes: [0x13202B, 0x529CB8, 0xD6EEF5],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.02, warmth: -0.13, tint: -0.02,
                contrast: 1.16, saturation: 0.94, blackLift: 0.038, highlightRoll: 0.22, midtoneGamma: 1.01,
                shadowR: -0.024, shadowG: 0.012, shadowB: 0.046,
                highlightR: -0.008, highlightG: 0.014, highlightB: 0.032,
                reds: HSLBandAdjustment(hueShift: -3, satScale: 0.96, lumShift: 0.0),
                yellows: HSLBandAdjustment(hueShift: -8, satScale: 0.85, lumShift: 0.0),
                greens: HSLBandAdjustment(hueShift: 16, satScale: 0.78, lumShift: -0.02),
                cyans: HSLBandAdjustment(hueShift: 6, satScale: 1.14, lumShift: 0.02),
                blues: HSLBandAdjustment(hueShift: -8, satScale: 1.12, lumShift: -0.02),
                magentas: HSLBandAdjustment(hueShift: 0, satScale: 0.90, lumShift: 0.0),
                grainAmount: 0.12, grainSize: 0.52, vignetteIntensity: 0.82, vignetteRadius: 1.35,
                halationAmount: 0.10, bloomAmount: 0.24, chromaticAberration: 0.18,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "cpm_d",
            code: "GR POS",
            name: "GR Positive",
            subtitle: "理光正片濃郁直出",
            category: .ccd,
            filmFormat: "Positive Film",
            eraTag: "POS+",
            isoLabel: "GR III",
            description: "致敬經典 Ricoh GR 正片色彩模式：飽滿深邃的暗部、俐落高對比與微暗角，街頭光影與晴空一拍即有大片質感。",
            bodyStyle: .matteStreetGR,
            accentHex: 0x4EA1FF,
            swatchHexes: [0x14181F, 0x3E7BB8, 0xE6C69C],
            lutSpec: FilmColorLUTSpec(
                exposureEV: -0.04, warmth: 0.035, tint: 0.01,
                contrast: 1.28, saturation: 1.18, blackLift: 0.015, highlightRoll: 0.16, midtoneGamma: 0.97,
                shadowR: -0.008, shadowG: 0.004, shadowB: 0.016,
                highlightR: 0.026, highlightG: 0.016, highlightB: -0.012,
                reds: HSLBandAdjustment(hueShift: -3, satScale: 1.14, lumShift: -0.02),
                yellows: HSLBandAdjustment(hueShift: -6, satScale: 1.08, lumShift: 0.0),
                greens: HSLBandAdjustment(hueShift: -10, satScale: 0.88, lumShift: -0.03),
                cyans: HSLBandAdjustment(hueShift: -8, satScale: 1.05, lumShift: -0.02),
                blues: HSLBandAdjustment(hueShift: -10, satScale: 1.16, lumShift: -0.05),
                magentas: HSLBandAdjustment(hueShift: 0, satScale: 1.02, lumShift: 0.0),
                grainAmount: 0.12, grainSize: 0.50, vignetteIntensity: 1.10, vignetteRadius: 1.25,
                halationAmount: 0.08, bloomAmount: 0.08, chromaticAberration: 0.06,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),

        // MARK: - 3. 電影 / 夜拍 (3)
        CameraProfile(
            id: "fxn_r",
            code: "FXN 800T",
            name: "FXN 800T",
            subtitle: "電影霓虹夜拍光暈",
            category: .cinema,
            filmFormat: "800T Cinema",
            eraTag: "800T",
            isoLabel: "ISO 800",
            description: "王家衛感 800T 鎢絲燈電影捲！冷冽深藍青陰影配搭路燈、車尾燈的迷人橘紅光暈（Halation），夜景與霓虹看板王者。",
            bodyStyle: .cinemaSLR,
            accentHex: 0xFF4238,
            swatchHexes: [0x0F222D, 0x2F889E, 0xFF5A36],
            lutSpec: FilmColorLUTSpec(
                exposureEV: -0.04, warmth: -0.145, tint: -0.035,
                contrast: 1.22, saturation: 1.14, blackLift: 0.028, highlightRoll: 0.22, midtoneGamma: 0.99,
                shadowR: -0.028, shadowG: 0.018, shadowB: 0.052,
                highlightR: 0.046, highlightG: 0.012, highlightB: -0.024,
                reds: HSLBandAdjustment(hueShift: -4, satScale: 1.22, lumShift: 0.02),
                yellows: HSLBandAdjustment(hueShift: -10, satScale: 1.14, lumShift: 0.02),
                greens: HSLBandAdjustment(hueShift: 18, satScale: 0.84, lumShift: -0.02),
                cyans: HSLBandAdjustment(hueShift: 6, satScale: 1.20, lumShift: 0.0),
                blues: HSLBandAdjustment(hueShift: -8, satScale: 1.15, lumShift: -0.02),
                magentas: HSLBandAdjustment(hueShift: -6, satScale: 1.14, lumShift: 0.0),
                grainAmount: 0.20, grainSize: 0.72, vignetteIntensity: 1.18, vignetteRadius: 1.24,
                halationAmount: 0.88, bloomAmount: 0.28, chromaticAberration: 0.18,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "ntc_16",
            code: "NTC 16",
            name: "NTC 16mm",
            subtitle: "青橘復古電影膠捲",
            category: .cinema,
            filmFormat: "16mm Movie",
            eraTag: "16MM",
            isoLabel: "500T",
            description: "16mm 獨立電影顆粒與經典青橘分離調色，柔霧微黑柔焦高光與厚實膠片感，隨手拍都像電影截圖。",
            bodyStyle: .cinemaSLR,
            accentHex: 0xE68545,
            swatchHexes: [0x14272B, 0xD97D45, 0xEAD4B2],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.02, warmth: 0.02, tint: -0.03,
                contrast: 1.16, saturation: 0.98, blackLift: 0.056, highlightRoll: 0.30, midtoneGamma: 1.01,
                shadowR: -0.022, shadowG: 0.024, shadowB: 0.034,
                highlightR: 0.054, highlightG: 0.024, highlightB: -0.030,
                reds: HSLBandAdjustment(hueShift: 6, satScale: 1.12, lumShift: 0.0),
                yellows: HSLBandAdjustment(hueShift: -12, satScale: 1.12, lumShift: 0.0),
                greens: HSLBandAdjustment(hueShift: -16, satScale: 0.68, lumShift: -0.04),
                cyans: HSLBandAdjustment(hueShift: 4, satScale: 1.12, lumShift: -0.02),
                blues: HSLBandAdjustment(hueShift: -16, satScale: 0.96, lumShift: -0.04),
                magentas: HSLBandAdjustment(hueShift: -6, satScale: 0.85, lumShift: 0.0),
                grainAmount: 0.26, grainSize: 0.92, vignetteIntensity: 1.08, vignetteRadius: 1.28,
                halationAmount: 0.48, bloomAmount: 0.30, chromaticAberration: 0.22,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "ektar_100",
            code: "EKTAR",
            name: "Ektar 100",
            subtitle: "極致濃郁正片風景",
            category: .cinema,
            filmFormat: "Slide 100",
            eraTag: "E100",
            isoLabel: "ISO 100",
            description: "超細膩顆粒與鮮明透徹色彩：深邃寶石藍天空、鮮活紅橘色塊與高微反差，風景、公路旅行與夕陽雲彩神機。",
            bodyStyle: .portraitSLR,
            accentHex: 0xFF5640,
            swatchHexes: [0x162238, 0xE64B3C, 0xF7C948],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.02, warmth: 0.045, tint: 0.015,
                contrast: 1.22, saturation: 1.26, blackLift: 0.018, highlightRoll: 0.16, midtoneGamma: 1.00,
                shadowR: -0.006, shadowG: 0.004, shadowB: 0.020,
                highlightR: 0.032, highlightG: 0.016, highlightB: -0.014,
                reds: HSLBandAdjustment(hueShift: -2, satScale: 1.24, lumShift: 0.0),
                yellows: HSLBandAdjustment(hueShift: -4, satScale: 1.16, lumShift: 0.02),
                greens: HSLBandAdjustment(hueShift: -6, satScale: 1.06, lumShift: 0.0),
                cyans: HSLBandAdjustment(hueShift: -4, satScale: 1.14, lumShift: 0.0),
                blues: HSLBandAdjustment(hueShift: -6, satScale: 1.22, lumShift: -0.04),
                magentas: HSLBandAdjustment(hueShift: 0, satScale: 1.12, lumShift: 0.0),
                grainAmount: 0.07, grainSize: 0.45, vignetteIntensity: 0.62, vignetteRadius: 1.44,
                halationAmount: 0.12, bloomAmount: 0.10, chromaticAberration: 0.05,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "kino_239",
            code: "KINO 239",
            name: "Kino 2.39 Scope",
            subtitle: "2.39:1 變形寬銀幕電影",
            category: .cinema,
            filmFormat: "250D Anamorphic",
            eraTag: "SCOPE",
            isoLabel: "250D",
            description: "好萊塢 250D 日光電影膠捲搭配 2.39:1 變形寬銀幕遮幅！青藍天空與暖金膚色交織、細膩戲院高光暈染與銀幕邊號。",
            bodyStyle: .cinemaSLR,
            accentHex: 0xF2B705,
            swatchHexes: [0x111E24, 0xD99B26, 0xF5E3B8],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.02, warmth: 0.015, tint: -0.025,
                contrast: 1.20, saturation: 1.04, blackLift: 0.040, highlightRoll: 0.28, midtoneGamma: 1.00,
                shadowR: -0.024, shadowG: 0.022, shadowB: 0.036,
                highlightR: 0.052, highlightG: 0.028, highlightB: -0.026,
                reds: HSLBandAdjustment(hueShift: 4, satScale: 1.12, lumShift: 0.0),
                yellows: HSLBandAdjustment(hueShift: -8, satScale: 1.14, lumShift: 0.01),
                greens: HSLBandAdjustment(hueShift: -12, satScale: 0.74, lumShift: -0.03),
                cyans: HSLBandAdjustment(hueShift: 6, satScale: 1.16, lumShift: 0.0),
                blues: HSLBandAdjustment(hueShift: -12, satScale: 1.04, lumShift: -0.03),
                magentas: HSLBandAdjustment(hueShift: -4, satScale: 0.90, lumShift: 0.0),
                grainAmount: 0.17, grainSize: 0.68, vignetteIntensity: 1.05, vignetteRadius: 1.28,
                halationAmount: 0.58, bloomAmount: 0.24, chromaticAberration: 0.20,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .cinemaAnamorphic, defaultLightLeak: false
            )
        ),

        // MARK: - 4. 拍立得 / 特殊 (5)
        CameraProfile(
            id: "inst_c",
            code: "INST C",
            name: "INST C",
            subtitle: "復古寶麗來厚相框",
            category: .special,
            filmFormat: "Instant 600",
            eraTag: "POLA",
            isoLabel: "ISO 640",
            description: "奶油柔霧褪色暗部、迷人微綠懷舊底色，自動沖印米白質感寶麗來經典厚相框與底部日期印記。",
            bodyStyle: .instantBox,
            accentHex: 0xF2C27B,
            swatchHexes: [0x363A32, 0xD9B98C, 0xF6F2E9],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.10, warmth: 0.055, tint: -0.035,
                contrast: 0.94, saturation: 0.86, blackLift: 0.092, highlightRoll: 0.30, midtoneGamma: 1.06,
                shadowR: 0.016, shadowG: 0.032, shadowB: 0.018,
                highlightR: 0.034, highlightG: 0.026, highlightB: -0.010,
                reds: HSLBandAdjustment(hueShift: 4, satScale: 0.88, lumShift: 0.02),
                yellows: HSLBandAdjustment(hueShift: -6, satScale: 0.92, lumShift: 0.02),
                greens: HSLBandAdjustment(hueShift: -8, satScale: 0.78, lumShift: 0.0),
                cyans: HSLBandAdjustment(hueShift: 4, satScale: 0.88, lumShift: 0.0),
                blues: HSLBandAdjustment(hueShift: -10, satScale: 0.82, lumShift: 0.0),
                magentas: HSLBandAdjustment(hueShift: 0, satScale: 0.84, lumShift: 0.0),
                grainAmount: 0.13, grainSize: 0.62, vignetteIntensity: 0.92, vignetteRadius: 1.28,
                halationAmount: 0.14, bloomAmount: 0.24, chromaticAberration: 0.18,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .instantPolaroid, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "mini_90",
            code: "MINI 90",
            name: "Instax Mini",
            subtitle: "日系清新迷你拍立得",
            category: .special,
            filmFormat: "Instax Mini",
            eraTag: "MINI",
            isoLabel: "ISO 800",
            description: "還原富士 Instax Mini 亮白柔粉青發色，搭配潔白直立式迷你拍立得相紙邊框，聚會自拍與日常紀錄超可愛。",
            bodyStyle: .instaxMiniBody,
            accentHex: 0x73D2DE,
            swatchHexes: [0x2A363D, 0x8AD5DF, 0xFAFAFC],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.16, warmth: -0.035, tint: -0.02,
                contrast: 1.04, saturation: 0.92, blackLift: 0.068, highlightRoll: 0.26, midtoneGamma: 1.08,
                shadowR: -0.008, shadowG: 0.022, shadowB: 0.034,
                highlightR: 0.018, highlightG: 0.020, highlightB: 0.014,
                reds: HSLBandAdjustment(hueShift: -2, satScale: 0.94, lumShift: 0.04),
                yellows: HSLBandAdjustment(hueShift: 4, satScale: 0.86, lumShift: 0.03),
                greens: HSLBandAdjustment(hueShift: 10, satScale: 0.86, lumShift: 0.02),
                cyans: HSLBandAdjustment(hueShift: 4, satScale: 1.08, lumShift: 0.02),
                blues: HSLBandAdjustment(hueShift: -6, satScale: 0.96, lumShift: 0.02),
                magentas: HSLBandAdjustment(hueShift: 4, satScale: 0.94, lumShift: 0.02),
                grainAmount: 0.10, grainSize: 0.52, vignetteIntensity: 0.60, vignetteRadius: 1.42,
                halationAmount: 0.08, bloomAmount: 0.24, chromaticAberration: 0.10,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .instaxMini, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "half_35",
            code: "HALF 35",
            name: "Half 35",
            subtitle: "雙格故事半格底片機",
            category: .special,
            filmFormat: "Half Frame",
            eraTag: "1/2×2",
            isoLabel: "72 EXP",
            description: "真實 35mm 半格機體驗！按兩次快門，把兩張直幅畫面拼在同一格膠片裡並加上經典橘色底片邊號。",
            bodyStyle: .halfFrame35,
            accentHex: 0xE65E42,
            swatchHexes: [0x211E1C, 0xD96C4A, 0xF2D8B8],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.05, warmth: 0.085, tint: 0.01,
                contrast: 1.14, saturation: 1.04, blackLift: 0.048, highlightRoll: 0.22, midtoneGamma: 1.02,
                shadowR: 0.022, shadowG: 0.014, shadowB: -0.008,
                highlightR: 0.042, highlightG: 0.022, highlightB: -0.024,
                reds: HSLBandAdjustment(hueShift: 4, satScale: 1.04, lumShift: 0.01),
                yellows: HSLBandAdjustment(hueShift: -7, satScale: 1.08, lumShift: 0.01),
                greens: HSLBandAdjustment(hueShift: -15, satScale: 0.76, lumShift: -0.02),
                cyans: HSLBandAdjustment(hueShift: -6, satScale: 0.90, lumShift: 0.0),
                blues: HSLBandAdjustment(hueShift: -10, satScale: 0.88, lumShift: -0.03),
                magentas: HSLBandAdjustment(hueShift: -4, satScale: 0.90, lumShift: 0.0),
                grainAmount: 0.20, grainSize: 0.72, vignetteIntensity: 1.05, vignetteRadius: 1.26,
                halationAmount: 0.20, bloomAmount: 0.14, chromaticAberration: 0.18,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .halfFrameDiptych, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "fisheye",
            code: "FISHEYE",
            name: "Lomo Fisheye",
            subtitle: "超廣角復古魚眼鏡頭",
            category: .special,
            filmFormat: "Fisheye 170°",
            eraTag: "LOMO",
            isoLabel: "X-PRO",
            description: "Dazz 招牌趣味魚眼鏡頭！真實球面廣角變形、濃郁 Lomo 負沖撞色、強烈鏡頭暗角與微色散，拍寵物、街頭與合照超好玩。",
            bodyStyle: .fisheyeLomo,
            accentHex: 0xFF9F1C,
            swatchHexes: [0x142620, 0xFF8C1A, 0x3EC7A6],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.04, warmth: 0.04, tint: -0.05,
                contrast: 1.26, saturation: 1.24, blackLift: 0.030, highlightRoll: 0.18, midtoneGamma: 1.02,
                shadowR: -0.018, shadowG: 0.034, shadowB: 0.028,
                highlightR: 0.058, highlightG: 0.036, highlightB: -0.034,
                reds: HSLBandAdjustment(hueShift: 5, satScale: 1.18, lumShift: 0.02),
                yellows: HSLBandAdjustment(hueShift: -8, satScale: 1.24, lumShift: 0.02),
                greens: HSLBandAdjustment(hueShift: 14, satScale: 1.12, lumShift: 0.0),
                cyans: HSLBandAdjustment(hueShift: 8, satScale: 1.20, lumShift: 0.02),
                blues: HSLBandAdjustment(hueShift: -10, satScale: 1.14, lumShift: -0.02),
                magentas: HSLBandAdjustment(hueShift: 6, satScale: 1.10, lumShift: 0.0),
                grainAmount: 0.19, grainSize: 0.74, vignetteIntensity: 1.65, vignetteRadius: 1.08,
                halationAmount: 0.24, bloomAmount: 0.16, chromaticAberration: 0.65,
                isFisheye: true, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "nega_135",
            code: "135 NEGA",
            name: "135 Film Strip",
            subtitle: "經典 35mm 齒孔邊框",
            category: .special,
            filmFormat: "35mm Sprocket",
            eraTag: "35MM",
            isoLabel: "DX 400",
            description: "純正復古膠片質感並自動壓印 35mm 實體膠捲齒孔與橘色 DX 邊號，免修圖直接發 IG 限動超吸睛。",
            bodyStyle: .retroPlastic,
            accentHex: 0xFF8C3B,
            swatchHexes: [0x121214, 0xE67E35, 0xF0D7B4],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.04, warmth: 0.095, tint: 0.01,
                contrast: 1.14, saturation: 1.05, blackLift: 0.046, highlightRoll: 0.24, midtoneGamma: 1.02,
                shadowR: 0.020, shadowG: 0.016, shadowB: -0.008,
                highlightR: 0.044, highlightG: 0.024, highlightB: -0.026,
                reds: HSLBandAdjustment(hueShift: 3, satScale: 1.05, lumShift: 0.01),
                yellows: HSLBandAdjustment(hueShift: -8, satScale: 1.10, lumShift: 0.02),
                greens: HSLBandAdjustment(hueShift: -14, satScale: 0.78, lumShift: -0.02),
                cyans: HSLBandAdjustment(hueShift: -6, satScale: 0.90, lumShift: 0.0),
                blues: HSLBandAdjustment(hueShift: -12, satScale: 0.88, lumShift: -0.03),
                magentas: HSLBandAdjustment(hueShift: -4, satScale: 0.90, lumShift: 0.0),
                grainAmount: 0.18, grainSize: 0.70, vignetteIntensity: 0.92, vignetteRadius: 1.32,
                halationAmount: 0.22, bloomAmount: 0.14, chromaticAberration: 0.16,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .filmSprocket135, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "slide_64",
            code: "SLIDE 64",
            name: "Kodachrome 64",
            subtitle: "經典柯達克羅姆幻燈片",
            category: .special,
            filmFormat: "35mm Slide",
            eraTag: "K64",
            isoLabel: "ISO 64",
            description: "傳奇正片幻燈膠捲！飽和深邃的紅與金黃、極低顆粒銳利度與厚實暗部，並自動裝裱復古 35mm 紙卡幻燈片框。",
            bodyStyle: .portraitSLR,
            accentHex: 0xE63946,
            swatchHexes: [0x171416, 0xD93842, 0xF5D27A],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.02, warmth: 0.06, tint: 0.01,
                contrast: 1.24, saturation: 1.22, blackLift: 0.016, highlightRoll: 0.16, midtoneGamma: 1.00,
                shadowR: 0.008, shadowG: 0.004, shadowB: -0.006,
                highlightR: 0.038, highlightG: 0.020, highlightB: -0.018,
                reds: HSLBandAdjustment(hueShift: -2, satScale: 1.26, lumShift: 0.0),
                yellows: HSLBandAdjustment(hueShift: -6, satScale: 1.18, lumShift: 0.02),
                greens: HSLBandAdjustment(hueShift: -10, satScale: 0.94, lumShift: -0.02),
                cyans: HSLBandAdjustment(hueShift: -6, satScale: 1.06, lumShift: -0.02),
                blues: HSLBandAdjustment(hueShift: -8, satScale: 1.16, lumShift: -0.04),
                magentas: HSLBandAdjustment(hueShift: 0, satScale: 1.04, lumShift: 0.0),
                grainAmount: 0.08, grainSize: 0.45, vignetteIntensity: 0.72, vignetteRadius: 1.38,
                halationAmount: 0.14, bloomAmount: 0.10, chromaticAberration: 0.06,
                isFisheye: false, isMonochrome: false, monoRedWeight: 0.3, monoGreenWeight: 0.59, monoBlueWeight: 0.11,
                frameStyle: .slideMount, defaultLightLeak: false
            )
        ),

        // MARK: - 5. 黑白 / 紀實 (2)
        CameraProfile(
            id: "gr_mono",
            code: "GR MONO",
            name: "GR High B&W",
            subtitle: "街拍高反差硬調黑白",
            category: .mono,
            filmFormat: "Tri-X 400",
            eraTag: "B&W+",
            isoLabel: "TX 400",
            description: "致敬森山大道街拍風格！內建橘黃濾鏡黑白通道混合（壓暗藍天、提亮膚色），極致深黑高反差與粗獷銀鹽顆粒。",
            bodyStyle: .matteStreetGR,
            accentHex: 0xE5E5EA,
            swatchHexes: [0x09090B, 0x6E6E73, 0xF5F5F7],
            lutSpec: FilmColorLUTSpec(
                exposureEV: -0.02, warmth: 0.0, tint: 0.0,
                contrast: 1.42, saturation: 0.0, blackLift: 0.014, highlightRoll: 0.14, midtoneGamma: 0.96,
                shadowR: 0.0, shadowG: 0.0, shadowB: 0.005,
                highlightR: 0.006, highlightG: 0.006, highlightB: 0.004,
                reds: .neutral, yellows: .neutral, greens: .neutral, cyans: .neutral, blues: .neutral, magentas: .neutral,
                grainAmount: 0.28, grainSize: 0.88, vignetteIntensity: 1.48, vignetteRadius: 1.15,
                halationAmount: 0.0, bloomAmount: 0.12, chromaticAberration: 0.0,
                isFisheye: false, isMonochrome: true, monoRedWeight: 0.42, monoGreenWeight: 0.48, monoBlueWeight: 0.10,
                frameStyle: .none, defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "ilford_hp5",
            code: "HP5 400",
            name: "Ilford HP5",
            subtitle: "溫潤銀鹽紀實黑白",
            category: .mono,
            filmFormat: "Ilford 400",
            eraTag: "HP5",
            isoLabel: "ISO 400",
            description: "寬容度極佳的經典英倫紀實黑白，層次細膩的銀灰中間調搭配一絲溫潤相紙暖棕，拍光影與人像耐看不刺眼。",
            bodyStyle: .matteStreetGR,
            accentHex: 0xC8BEB0,
            swatchHexes: [0x1C1B19, 0x8A8379, 0xEAE4DA],
            lutSpec: FilmColorLUTSpec(
                exposureEV: 0.06, warmth: 0.0, tint: 0.0,
                contrast: 1.12, saturation: 0.0, blackLift: 0.055, highlightRoll: 0.26, midtoneGamma: 1.04,
                shadowR: 0.014, shadowG: 0.010, shadowB: 0.002,
                highlightR: 0.022, highlightG: 0.016, highlightB: 0.004,
                reds: .neutral, yellows: .neutral, greens: .neutral, cyans: .neutral, blues: .neutral, magentas: .neutral,
                grainAmount: 0.19, grainSize: 0.68, vignetteIntensity: 0.85, vignetteRadius: 1.35,
                halationAmount: 0.0, bloomAmount: 0.16, chromaticAberration: 0.0,
                isFisheye: false, isMonochrome: true, monoRedWeight: 0.34, monoGreenWeight: 0.54, monoBlueWeight: 0.12,
                frameStyle: .none, defaultLightLeak: false
            )
        )
    ]

    static func profile(for id: String) -> CameraProfile {
        allCameras.first(where: { $0.id == id }) ?? allCameras[0]
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
