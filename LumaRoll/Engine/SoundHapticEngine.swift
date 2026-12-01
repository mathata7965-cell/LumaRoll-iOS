import UIKit
import AVFoundation

final class SoundHapticEngine {
    static let shared = SoundHapticEngine()

    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let selectionGen = UISelectionFeedbackGenerator()
    private let notificationGen = UINotificationFeedbackGenerator()

    private var shutterPlayer: AVAudioPlayer?
    private var dialPlayer: AVAudioPlayer?
    private var beepPlayer: AVAudioPlayer?

    var soundEnabled: Bool = true

    private init() {
        configureAudioSession()
        prepareSynthesizedSounds()
        heavyImpact.prepare()
        selectionGen.prepare()
    }

    private func configureAudioSession() {
        do {
            // .ambient respects the hardware silent switch and never pauses background music
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // Non-fatal: haptics still work even if audio session setup fails
        }
    }

    private func prepareSynthesizedSounds() {
        if let shutterWav = makeMechanicalShutterWav() {
            shutterPlayer = try? AVAudioPlayer(data: shutterWav)
            shutterPlayer?.volume = 0.65
            shutterPlayer?.prepareToPlay()
        }
        if let dialWav = makeDialClickWav() {
            dialPlayer = try? AVAudioPlayer(data: dialWav)
            dialPlayer?.volume = 0.35
            dialPlayer?.prepareToPlay()
        }
        if let beepWav = makeTimerBeepWav() {
            beepPlayer = try? AVAudioPlayer(data: beepWav)
            beepPlayer?.volume = 0.45
            beepPlayer?.prepareToPlay()
        }
    }

    func playShutter() {
        heavyImpact.impactOccurred(intensity: 0.95)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) { [weak self] in
            self?.lightImpact.impactOccurred(intensity: 0.6)
        }
        guard soundEnabled else { return }
        shutterPlayer?.currentTime = 0
        shutterPlayer?.play()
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
        let duration: Double = 0.165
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

            // Subtle spring settle (95ms - 160ms)
            if t >= 0.095 {
                let dt = t - 0.095
                let env = exp(-dt * 45.0) * 0.16
                val += sin(2.0 * .pi * 120.0 * dt) * env
            }

            let clamped = max(-1.0, min(1.0, val * 0.9))
            samples[i] = Int16(clamped * Double(Int16.max))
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
        appendLE(UInt16(1)) // PCM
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
