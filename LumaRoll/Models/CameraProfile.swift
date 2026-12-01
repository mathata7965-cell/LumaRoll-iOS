import SwiftUI

enum CameraBodyStyle: String, Codable, Hashable {
    case classicCompact    // CPM35
    case silverRangefinder // CLASSIC U
    case retroPlastic      // D CLASSIC
    case y2kMetallicCCD    // CCD R
    case cinemaSLR         // FXN R
    case instantBox        // INST C
    case halfFrame35       // HALF 35
    case matteStreetGR     // GR MONO
}

struct FilmRecipe: Codable, Hashable {
    // Temperature & Tint (neutral = 6500K, tint 0)
    // Higher targetTemp warms the image; lower cools it
    let temperature: CGFloat
    let tint: CGFloat

    // Basic color controls
    let saturation: CGFloat
    let contrast: CGFloat
    let brightness: CGFloat

    // 5-point film tone curve (y values at x = 0, 0.25, 0.5, 0.75, 1.0)
    let curveBlack: CGFloat
    let curveShadow: CGFloat
    let curveMid: CGFloat
    let curveHighlight: CGFloat
    let curveWhite: CGFloat

    // Subtle RGB channel matrix multipliers + shadow/highlight bias
    let redGain: CGFloat
    let greenGain: CGFloat
    let blueGain: CGFloat
    let redBias: CGFloat
    let greenBias: CGFloat
    let blueBias: CGFloat

    // Film physics
    let grainAmount: CGFloat       // 0.0 ... 0.35
    let vignetteIntensity: CGFloat // 0.0 ... 2.2
    let vignetteRadius: CGFloat    // 0.8 ... 2.0
    let halationAmount: CGFloat    // 0.0 ... 0.8 (warm red-orange glow on bright highlights)
    let bloomAmount: CGFloat       // 0.0 ... 0.5 (soft highlight bloom)
    let isMonochrome: Bool
    let isInstantFrame: Bool
    let isHalfFrame: Bool
    let defaultLightLeak: Bool
}

struct CameraProfile: Identifiable, Hashable, Codable {
    let id: String
    let code: String
    let name: String
    let subtitle: String
    let filmFormat: String
    let eraTag: String
    let isoLabel: String
    let description: String
    let bodyStyle: CameraBodyStyle
    let accentHex: UInt32
    let secondaryHex: UInt32
    let recipe: FilmRecipe

    var accentColor: Color {
        Color(hex: accentHex)
    }

    var secondaryColor: Color {
        Color(hex: secondaryHex)
    }

    static let allCameras: [CameraProfile] = [
        CameraProfile(
            id: "cpm35",
            code: "CPM35",
            name: "CPM 35",
            subtitle: "經典暖調底片",
            filmFormat: "35mm Color",
            eraTag: "1994",
            isoLabel: "ISO 400",
            description: "致敬經典 35mm 柯達暖調負片，自帶柔潤琥珀高光、溫潤膚色與自然膠片顆粒，日常人像與夕陽街拍百搭。",
            bodyStyle: .classicCompact,
            accentHex: 0xFF7A2F,
            secondaryHex: 0x2B2420,
            recipe: FilmRecipe(
                temperature: 7350,
                tint: 6,
                saturation: 1.08,
                contrast: 1.06,
                brightness: 0.01,
                curveBlack: 0.045,
                curveShadow: 0.24,
                curveMid: 0.52,
                curveHighlight: 0.78,
                curveWhite: 0.965,
                redGain: 1.04,
                greenGain: 1.00,
                blueGain: 0.93,
                redBias: 0.015,
                greenBias: 0.008,
                blueBias: -0.006,
                grainAmount: 0.16,
                vignetteIntensity: 0.85,
                vignetteRadius: 1.35,
                halationAmount: 0.24,
                bloomAmount: 0.14,
                isMonochrome: false,
                isInstantFrame: false,
                isHalfFrame: false,
                defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "classic_u",
            code: "CLASSIC U",
            name: "Classic U",
            subtitle: "日系空氣青綠",
            filmFormat: "35mm Fuji",
            eraTag: "1998",
            isoLabel: "ISO 200",
            description: "清透日系膠片色調，暗部帶一抹柔和青綠，高光輕盈通透不死白，晴天海邊與咖啡館最出片。",
            bodyStyle: .silverRangefinder,
            accentHex: 0x38B88A,
            secondaryHex: 0x1E2A27,
            recipe: FilmRecipe(
                temperature: 6100,
                tint: -14,
                saturation: 0.96,
                contrast: 1.02,
                brightness: 0.02,
                curveBlack: 0.055,
                curveShadow: 0.26,
                curveMid: 0.53,
                curveHighlight: 0.79,
                curveWhite: 0.975,
                redGain: 0.96,
                greenGain: 1.03,
                blueGain: 1.02,
                redBias: -0.008,
                greenBias: 0.016,
                blueBias: 0.012,
                grainAmount: 0.13,
                vignetteIntensity: 0.65,
                vignetteRadius: 1.45,
                halationAmount: 0.10,
                bloomAmount: 0.18,
                isMonochrome: false,
                isInstantFrame: false,
                isHalfFrame: false,
                defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "d_classic",
            code: "D CLASSIC",
            name: "D Classic",
            subtitle: "復古傻瓜機",
            filmFormat: "Point & Shoot",
            eraTag: "1988",
            isoLabel: "ISO 400",
            description: "80 年代口袋膠片機質感，對比濃郁、暗角迷人，帶微微懷舊金棕與偶發底片漏光氛圍。",
            bodyStyle: .retroPlastic,
            accentHex: 0xE5A93B,
            secondaryHex: 0x26211B,
            recipe: FilmRecipe(
                temperature: 7600,
                tint: 10,
                saturation: 1.12,
                contrast: 1.12,
                brightness: -0.01,
                curveBlack: 0.06,
                curveShadow: 0.22,
                curveMid: 0.50,
                curveHighlight: 0.77,
                curveWhite: 0.94,
                redGain: 1.06,
                greenGain: 1.01,
                blueGain: 0.90,
                redBias: 0.022,
                greenBias: 0.010,
                blueBias: -0.012,
                grainAmount: 0.21,
                vignetteIntensity: 1.25,
                vignetteRadius: 1.20,
                halationAmount: 0.28,
                bloomAmount: 0.12,
                isMonochrome: false,
                isInstantFrame: false,
                isHalfFrame: false,
                defaultLightLeak: true
            )
        ),
        CameraProfile(
            id: "ccd_r",
            code: "CCD R",
            name: "CCD R",
            subtitle: "千禧年數位卡片機",
            filmFormat: "2004 CCD",
            eraTag: "2004",
            isoLabel: "CCD 5MP",
            description: "還原 2000 年代早期 CCD 感光元件冷藍高光、微洋紅膚色與閃光燈直閃氛圍，Y2K 夜市與室內人像首選。",
            bodyStyle: .y2kMetallicCCD,
            accentHex: 0x5BA8FF,
            secondaryHex: 0x1D2430,
            recipe: FilmRecipe(
                temperature: 5650,
                tint: 12,
                saturation: 1.16,
                contrast: 1.10,
                brightness: 0.025,
                curveBlack: 0.025,
                curveShadow: 0.24,
                curveMid: 0.53,
                curveHighlight: 0.81,
                curveWhite: 0.99,
                redGain: 0.99,
                greenGain: 1.00,
                blueGain: 1.07,
                redBias: 0.008,
                greenBias: -0.004,
                blueBias: 0.018,
                grainAmount: 0.11,
                vignetteIntensity: 0.55,
                vignetteRadius: 1.50,
                halationAmount: 0.06,
                bloomAmount: 0.28,
                isMonochrome: false,
                isInstantFrame: false,
                isHalfFrame: false,
                defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "fxn_r",
            code: "FXN R",
            name: "FXN 800T",
            subtitle: "電影夜拍霓虹",
            filmFormat: "800T Cinema",
            eraTag: "CINE",
            isoLabel: "ISO 800",
            description: "靈感來自 800T 鎢絲燈電影捲，陰影冷冽深藍，路燈與霓虹高光散發迷人橘紅光暈（Halation），越夜越美。",
            bodyStyle: .cinemaSLR,
            accentHex: 0xFF4238,
            secondaryHex: 0x18212B,
            recipe: FilmRecipe(
                temperature: 5400,
                tint: -8,
                saturation: 1.14,
                contrast: 1.15,
                brightness: -0.015,
                curveBlack: 0.035,
                curveShadow: 0.21,
                curveMid: 0.49,
                curveHighlight: 0.78,
                curveWhite: 0.96,
                redGain: 1.02,
                greenGain: 0.99,
                blueGain: 1.06,
                redBias: -0.005,
                greenBias: 0.006,
                blueBias: 0.026,
                grainAmount: 0.19,
                vignetteIntensity: 1.15,
                vignetteRadius: 1.25,
                halationAmount: 0.68,
                bloomAmount: 0.24,
                isMonochrome: false,
                isInstantFrame: false,
                isHalfFrame: false,
                defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "inst_c",
            code: "INST C",
            name: "INST C",
            subtitle: "復古拍立得相紙",
            filmFormat: "Instant Film",
            eraTag: "INST",
            isoLabel: "ISO 800",
            description: "奶油柔霧粉彩發色、微褪色暗部，自動沖印經典米白質感拍立得厚相框與底部手寫風日期標記。",
            bodyStyle: .instantBox,
            accentHex: 0xF2C27B,
            secondaryHex: 0x2E2822,
            recipe: FilmRecipe(
                temperature: 7050,
                tint: -4,
                saturation: 0.88,
                contrast: 0.94,
                brightness: 0.035,
                curveBlack: 0.095,
                curveShadow: 0.29,
                curveMid: 0.55,
                curveHighlight: 0.80,
                curveWhite: 0.955,
                redGain: 1.02,
                greenGain: 1.01,
                blueGain: 0.95,
                redBias: 0.024,
                greenBias: 0.020,
                blueBias: 0.010,
                grainAmount: 0.12,
                vignetteIntensity: 0.90,
                vignetteRadius: 1.30,
                halationAmount: 0.14,
                bloomAmount: 0.22,
                isMonochrome: false,
                isInstantFrame: true,
                isHalfFrame: false,
                defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "half_35",
            code: "HALF 35",
            name: "Half 35",
            subtitle: "雙格半格底片機",
            filmFormat: "Half Frame",
            eraTag: "1/2×2",
            isoLabel: "72 EXP",
            description: "真實半格機體驗！按兩次快門將兩張直幅故事自動拼成一張 35mm 雙連畫底片，附帶底片齒孔邊號。",
            bodyStyle: .halfFrame35,
            accentHex: 0xE65E42,
            secondaryHex: 0x2A2220,
            recipe: FilmRecipe(
                temperature: 7200,
                tint: 4,
                saturation: 1.04,
                contrast: 1.08,
                brightness: 0.005,
                curveBlack: 0.05,
                curveShadow: 0.24,
                curveMid: 0.51,
                curveHighlight: 0.77,
                curveWhite: 0.95,
                redGain: 1.03,
                greenGain: 1.00,
                blueGain: 0.94,
                redBias: 0.014,
                greenBias: 0.008,
                blueBias: -0.004,
                grainAmount: 0.20,
                vignetteIntensity: 1.05,
                vignetteRadius: 1.25,
                halationAmount: 0.20,
                bloomAmount: 0.12,
                isMonochrome: false,
                isInstantFrame: false,
                isHalfFrame: true,
                defaultLightLeak: false
            )
        ),
        CameraProfile(
            id: "gr_mono",
            code: "GR MONO",
            name: "GR Mono",
            subtitle: "街拍高反差黑白",
            filmFormat: "B&W 400",
            eraTag: "MONO",
            isoLabel: "TX 400",
            description: "致敬經典街拍黑白銀鹽，深沉純黑暗部、銀亮高光與粗獷顆粒感，隨手拍都有紀實攝影張力。",
            bodyStyle: .matteStreetGR,
            accentHex: 0xD6D6DC,
            secondaryHex: 0x1D1D20,
            recipe: FilmRecipe(
                temperature: 6500,
                tint: 0,
                saturation: 0.0,
                contrast: 1.32,
                brightness: -0.02,
                curveBlack: 0.02,
                curveShadow: 0.19,
                curveMid: 0.50,
                curveHighlight: 0.82,
                curveWhite: 0.985,
                redGain: 1.0,
                greenGain: 1.0,
                blueGain: 1.0,
                redBias: 0.0,
                greenBias: 0.0,
                blueBias: 0.0,
                grainAmount: 0.28,
                vignetteIntensity: 1.45,
                vignetteRadius: 1.15,
                halationAmount: 0.0,
                bloomAmount: 0.10,
                isMonochrome: true,
                isInstantFrame: false,
                isHalfFrame: false,
                defaultLightLeak: false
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
