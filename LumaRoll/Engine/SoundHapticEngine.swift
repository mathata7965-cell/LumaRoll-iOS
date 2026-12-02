import UIKit
import AVFoundation

final class SoundHapticEngine {
    static let shared = SoundHapticEngine()

    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let selectionGen = UISelectionFeedbackGenerator()
    private let notificationGen = UINotificationFeedbackGenerator()

    private var shutter35mmPlayer: AVAudioPlayer?
    private var shutterInstantPlayer: AVAudioPlayer?
    private var shutterCCDPlayer: AVAudioPlayer?
    private var dialPlayer: AVAudioPlayer?
    private var beepPlayer: AVAudioPlayer?

    var soundEnabled: Bool = true

    private init() {
        configureAudioSession()
        prepareSynthesizedSounds()
        heavyImpact.prepare()
        mediumImpact.prepare()
        selectionGen.prepare()
    }

    private func configureAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // Non-fatal: haptics still work even if audio session setup fails
        }
    }

    private func prepareSynthesizedSounds() {
        if let wav35 = makeMechanicalShutterWav() {
            shutter35mmPlayer = try? AVAudioPlayer(data: wav35)
            shutter35mmPlayer?.volume = 0.68
            shutter35mmPlayer?.prepareToPlay()
        }
        if let wavInst = makeInstantEjectShutterWav() {
            shutterInstantPlayer = try? AVAudioPlayer(data: wavInst)
            shutterInstantPlayer?.volume = 0.65
            shutterInstantPlayer?.prepareToPlay()
        }
        if let wavCCD = makeCCDShutterWav() {
            shutterCCDPlayer = try? AVAudioPlayer(data: wavCCD)
            shutterCCDPlayer?.volume = 0.55
            shutterCCDPlayer?.prepareToPlay()
        }
        if let dialWav = makeDialClickWav() {
            dialPlayer = try? AVAudioPlayer(data: dialWav)
            dialPlayer?.volume = 0.36
            dialPlayer?.prepareToPlay()
        }
        if let beepWav = makeTimerBeepWav() {
            beepPlayer = try? AVAudioPlayer(data: beepWav)
            beepPlayer?.volume = 0.45
            beepPlayer?.prepareToPlay()
        }
    }

    func playShutter(style: ShutterSoundStyle = .mechanical35mm) {
        switch style {
        case .mechanical35mm:
            heavyImpact.impactOccurred(intensity: 0.95)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) { [weak self] in
                self?.lightImpact.impactOccurred(intensity: 0.62)
            }
            guard soundEnabled else { return }
            shutter35mmPlayer?.currentTime = 0
            shutter35mmPlayer?.play()

        case .instantEject:
            heavyImpact.impactOccurred(intensity: 1.0)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { [weak self] in
                self?.mediumImpact.impactOccurred(intensity: 0.55)
            }
            guard soundEnabled else { return }
            shutterInstantPlayer?.currentTime = 0
            shutterInstantPlayer?.play()

        case .ccdDigital:
            mediumImpact.impactOccurred(intensity: 0.72)
            guard soundEnabled else { return }
            shutterCCDPlayer?.currentTime = 0
            shutterCCDPlayer?.play()
        }
    }

    func playDialTick() {
        selectionGen.selectionChanged()
        guard soundEnabled else { return }
        dialPlayer?.currentTime = 0
        dialPlayer?.play()
    }

    func playButtonTap() {
        lightImpact.impactOccurred(intensity: 0.7)
    }

    func playCountdownTick() {
        mediumImpact.impactOccurred(intensity: 0.65)
        guard soundEnabled else { return }
        beepPlayer?.currentTime = 0
        beepPlayer?.play()
    }

    func playSuccess() {
        notificationGen.notificationOccurred(.success)
    }

    // MARK: - Pure PCM WAV Mechanical Camera Synthesis

    private func makeMechanicalShutterWav() -> Data? {
        let sampleRate: Double = 44100
        let duration: Double = 0.24
        let totalSamples = Int(sampleRate * duration)
        var samples = [Int16](repeating: 0, count: totalSamples)
        var rngState: UInt64 = 0x5EED_CAFE_1998

        func nextWhite() -> Double {
            rngState = rngState &* 6364136223846793005 &+ 1442695040888963407
            let norm = Double((rngState >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
            return norm * 2.0 - 1.0
        }

        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            var val: Double = 0.0

            // First curtain snap (0ms - 28ms)
            if t < 0.028 {
                let env = exp(-t * 175.0)
                let body = sin(2.0 * .pi * 220.0 * t) * 0.45 + sin(2.0 * .pi * 1650.0 * t) * 0.25
                val += (body + nextWhite() * 0.65) * env
            }

            // Second curtain snap (55ms - 95ms)
            if t >= 0.055 && t < 0.095 {
                let dt = t - 0.055
                let env = exp(-dt * 155.0)
                let body = sin(2.0 * .pi * 290.0 * dt) * 0.4 + sin(2.0 * .pi * 2200.0 * dt) * 0.22
                val += (body + nextWhite() * 0.55) * env * 0.85
            }

            // Subtle film advance spring/gear wind (100ms - 230ms)
            if t >= 0.10 {
                let dt = t - 0.10
                let env = exp(-dt * 28.0) * 0.18
                let gear = sin(2.0 * .pi * 410.0 * dt) * 0.45 + sin(2.0 * .pi * 920.0 * dt) * 0.25
                val += (gear + nextWhite() * 0.15) * env
            }

            let clamped = max(-1.0, min(1.0, val * 0.9))
            samples[i] = Int16(clamped * Double(Int16.max))
        }

        return encodeWav(samples: samples, sampleRate: Int(sampleRate))
    }

    private func makeInstantEjectShutterWav() -> Data? {
        let sampleRate: Double = 44100
        let duration: Double = 0.36
        let totalSamples = Int(sampleRate * duration)
        var samples = [Int16](repeating: 0, count: totalSamples)
        var rngState: UInt64 = 0x1977_9090_BEEF

        func nextWhite() -> Double {
            rngState = rngState &* 6364136223846793005 &+ 1442695040888963407
            let norm = Double((rngState >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
            return norm * 2.0 - 1.0
        }

        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            var val: Double = 0.0

            // Deep Polaroid plastic leaf shutter clack (0ms - 45ms)
            if t < 0.045 {
                let env = exp(-t * 110.0)
                let body = sin(2.0 * .pi * 155.0 * t) * 0.60 + sin(2.0 * .pi * 780.0 * t) * 0.28
                val += (body + nextWhite() * 0.45) * env
            }

            // Roller ejection motor whir (75ms - 350ms)
            if t >= 0.075 {
                let dt = t - 0.075
                let fadeIn = min(1.0, dt / 0.03)
                let fadeOut = exp(-max(0.0, dt - 0.14) * 14.0)
                let motor = sin(2.0 * .pi * 185.0 * dt) * 0.30
                    + sin(2.0 * .pi * 370.0 * dt) * 0.22
                    + sin(2.0 * .pi * 555.0 * dt) * 0.12
                val += (motor + nextWhite() * 0.14) * fadeIn * fadeOut * 0.42
            }

            let clamped = max(-1.0, min(1.0, val * 0.92))
            samples[i] = Int16(clamped * Double(Int16.max))
        }

        return encodeWav(samples: samples, sampleRate: Int(sampleRate))
    }

    private func makeCCDShutterWav() -> Data? {
        let sampleRate: Double = 44100
        let duration: Double = 0.095
        let totalSamples = Int(sampleRate * duration)
        var samples = [Int16](repeating: 0, count: totalSamples)

        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            var val: Double = 0.0

            if t < 0.035 {
                let env = exp(-t * 140.0)
                val += (sin(2.0 * .pi * 2450.0 * t) * 0.45 + sin(2.0 * .pi * 1220.0 * t) * 0.35) * env
            }
            if t >= 0.038 && t < 0.085 {
                let dt = t - 0.038
                let env = exp(-dt * 120.0)
                val += (sin(2.0 * .pi * 3100.0 * dt) * 0.35 + sin(2.0 * .pi * 1550.0 * dt) * 0.3) * env * 0.75
            }

            samples[i] = Int16(max(-1.0, min(1.0, val * 0.8)) * Double(Int16.max))
        }
        return encodeWav(samples: samples, sampleRate: Int(sampleRate))
    }

    private func makeDialClickWav() -> Data? {
        let sampleRate: Double = 44100
        let totalSamples = Int(sampleRate * 0.018)
        var samples = [Int16](repeating: 0, count: totalSamples)
        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            let env = exp(-t * 320.0)
            let val = (sin(2.0 * .pi * 1950.0 * t) * 0.6 + sin(2.0 * .pi * 760.0 * t) * 0.4) * env * 0.55
            samples[i] = Int16(max(-1.0, min(1.0, val)) * Double(Int16.max))
        }
        return encodeWav(samples: samples, sampleRate: Int(sampleRate))
    }

    private func makeTimerBeepWav() -> Data? {
        let sampleRate: Double = 44100
        let totalSamples = Int(sampleRate * 0.065)
        var samples = [Int16](repeating: 0, count: totalSamples)
        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            let attack = min(1.0, t / 0.005)
            let decay = exp(-t * 38.0)
            let val = sin(2.0 * .pi * 1180.0 * t) * attack * decay * 0.45
            samples[i] = Int16(max(-1.0, min(1.0, val)) * Double(Int16.max))
        }
        return encodeWav(samples: samples, sampleRate: Int(sampleRate))
    }

    private func encodeWav(samples: [Int16], sampleRate: Int) -> Data {
        var data = Data()
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate: UInt32 = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign: UInt16 = numChannels * (bitsPerSample / 8)
        let dataSize: UInt32 = UInt32(samples.count * 2)
        let chunkSize: UInt32 = 36 + dataSize

        func appendLE<T: FixedWidthInteger>(_ value: T) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        data.append("RIFF".data(using: .ascii)!)
        appendLE(chunkSize)
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!)
        appendLE(UInt32(16))
        appendLE(UInt16(1))
        appendLE(numChannels)
        appendLE(UInt32(sampleRate))
        appendLE(byteRate)
        appendLE(blockAlign)
        appendLE(bitsPerSample)
        data.append("data".data(using: .ascii)!)
        appendLE(dataSize)

        for s in samples {
            appendLE(s)
        }
        return data
    }
}
