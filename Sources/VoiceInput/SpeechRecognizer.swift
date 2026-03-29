import Speech
import AVFoundation

/// 流式语音识别，基于 Apple SFSpeechRecognizer
/// 自动检测识别器重置，累积所有文本不丢失
final class SpeechRecognizer {
    var onTranscription: ((String, Bool) -> Void)?
    var onError: ((Error) -> Void)?

    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    // 累积策略：当识别器重置（文字变短）时，把之前的文字存入 confirmed
    private var confirmedText: String = ""
    private var previousPartial: String = ""
    private var isActive = false

    var locale: Locale = Locale(identifier: "zh-CN") {
        didSet {
            recognizer = SFSpeechRecognizer(locale: locale)
        }
    }

    init() {
        recognizer = SFSpeechRecognizer(locale: locale)
    }

    static func requestAuthorization(completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                completion(status == .authorized)
            }
        }
    }

    func startStreaming() {
        _ = stopStreaming()
        confirmedText = ""
        previousPartial = ""
        isActive = true
        beginRecognitionTask()
    }

    func appendBuffer(_ buffer: AVAudioPCMBuffer) {
        request?.append(buffer)
    }

    /// 同步停止，立即返回当前已有文本
    func stopStreaming() -> String? {
        isActive = false
        request?.endAudio()
        // 不立即 cancel，让识别器处理剩余音频
        let full = fullText()
        // 延迟清理，给识别器时间处理最后的缓冲
        let capturedTask = task
        let capturedRequest = request
        task = nil
        request = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            capturedTask?.cancel()
            _ = capturedRequest  // prevent premature dealloc
        }
        confirmedText = ""
        previousPartial = ""
        return full.isEmpty ? nil : full
    }

    /// 异步停止，等待识别器处理完最后的音频后回调最终文本
    func stopStreamingAsync(completion: @escaping (String?) -> Void) {
        isActive = false
        request?.endAudio()

        // 给识别器最多 1.5 秒处理剩余音频
        var completed = false
        let originalCallback = onTranscription
        onTranscription = { [weak self] text, isFinal in
            guard let self, !completed else { return }
            // 持续更新文本
            DispatchQueue.main.async {
                originalCallback?(text, isFinal)
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard !completed else { return }
            completed = true
            let full = self?.fullText()
            self?.task?.cancel()
            self?.task = nil
            self?.request = nil
            self?.confirmedText = ""
            self?.previousPartial = ""
            self?.onTranscription = originalCallback
            completion(full?.isEmpty == true ? nil : full)
        }
    }

    private func fullText() -> String {
        let combined = confirmedText + previousPartial
        return combined.trimmingCharacters(in: .whitespaces)
    }

    // MARK: - 识别任务

    private func beginRecognitionTask() {
        guard isActive else { return }

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if recognizer?.supportsOnDeviceRecognition == true {
            req.requiresOnDeviceRecognition = true
        }
        // 不限制转录时长
        req.addsPunctuation = true
        request = req

        task = recognizer?.recognitionTask(with: req) { [weak self] result, error in
            guard let self, self.isActive else { return }

            if let result {
                let text = result.bestTranscription.formattedString

                // 检测识别器重置：当前文字比上次短很多，说明前面的被丢了
                if !self.previousPartial.isEmpty && text.count < self.previousPartial.count / 2 {
                    // 识别器发生了重置，保存之前的文字
                    let sep = self.confirmedText.isEmpty ? "" : ""
                    self.confirmedText += sep + self.previousPartial
                    NSLog("[SpeechRecognizer] 检测到重置，已保存: %d 字符，新段: %@",
                          self.confirmedText.count, text)
                }

                self.previousPartial = text

                let accumulated = self.fullText()
                DispatchQueue.main.async {
                    self.onTranscription?(accumulated, result.isFinal)
                }

                // 段结束，保存并重新开始
                if result.isFinal {
                    let sep = self.confirmedText.isEmpty ? "" : ""
                    self.confirmedText += sep + self.previousPartial
                    self.previousPartial = ""
                    self.beginRecognitionTask()
                }
            }

            if let error {
                let code = (error as NSError).code
                if (code == 216 || code == 1101) && self.isActive {
                    // 超时或无输入，保存当前文字并重启
                    if !self.previousPartial.isEmpty {
                        let sep = self.confirmedText.isEmpty ? "" : ""
                        self.confirmedText += sep + self.previousPartial
                        self.previousPartial = ""
                    }
                    self.beginRecognitionTask()
                } else if code != 1 {
                    DispatchQueue.main.async {
                        self.onError?(error)
                    }
                }
            }
        }
    }
}
