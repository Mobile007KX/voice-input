import AVFoundation

/// 音频录制引擎，提供 PCM 缓冲区和实时 RMS 电平
final class AudioEngine {
    var onAudioBuffer: ((AVAudioPCMBuffer) -> Void)?
    var onAudioLevel: ((Float) -> Void)?   // 0.0 ~ 1.0

    private let engine = AVAudioEngine()
    private var isRunning = false

    func start() throws {
        guard !isRunning else { return }

        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            self.onAudioBuffer?(buffer)

            let rms = Self.computeRMS(buffer)
            DispatchQueue.main.async {
                self.onAudioLevel?(rms)
            }
        }

        engine.prepare()
        try engine.start()
        isRunning = true
    }

    func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
    }

    var inputFormat: AVAudioFormat {
        engine.inputNode.outputFormat(forBus: 0)
    }

    // MARK: - RMS 计算

    private static func computeRMS(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData else { return 0 }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return 0 }

        var sumOfSquares: Float = 0
        let samples = data[0]
        for i in 0..<count {
            let s = samples[i]
            sumOfSquares += s * s
        }
        let rms = sqrtf(sumOfSquares / Float(count))

        // 将 RMS（通常 0~0.3）映射到 0~1 范围，并做分贝加权使小声也可见
        let db = 20 * log10f(max(rms, 1e-6))
        let normalized = (db + 50) / 50    // -50dB → 0, 0dB → 1
        return min(max(normalized, 0), 1)
    }
}
