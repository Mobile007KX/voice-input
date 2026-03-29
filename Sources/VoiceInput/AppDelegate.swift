import AppKit
import AVFoundation

/// 应用主协调器，串联所有模块
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let menuBar = MenuBarController()
    private let fnMonitor = FnKeyMonitor()
    private let audioEngine = AudioEngine()
    private let speechRecognizer = SpeechRecognizer()
    private let floatingPanel = FloatingPanel()
    private let textInjector = TextInjector()
    private let llmRefiner = LLMRefiner()

    private lazy var settingsController = SettingsWindowController()

    private var isRecording = false
    private var currentTranscription = ""

    // MARK: - 生命周期

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSLog("[VoiceInput] 应用启动")

        // 注册默认设置
        UserDefaults.standard.register(defaults: [
            "selectedLanguage": "zh-CN",
            "llmEnabled": false,
        ])

        // 请求权限
        FnKeyMonitor.ensureAccessibility()
        SpeechRecognizer.requestAuthorization { granted in
            if !granted {
                print("[AppDelegate] 语音识别权限未授予")
            }
        }
        requestMicrophonePermission()

        // 设置语言
        let lang = UserDefaults.standard.string(forKey: "selectedLanguage") ?? "zh-CN"
        speechRecognizer.locale = Locale(identifier: lang)

        // 配置菜单栏
        menuBar.setup()
        menuBar.onLanguageChanged = { [weak self] langID in
            self?.speechRecognizer.locale = Locale(identifier: langID)
        }
        menuBar.onLLMToggled = { enabled in
            print("[AppDelegate] LLM refinement: \(enabled ? "启用" : "禁用")")
        }
        menuBar.onOpenSettings = { [weak self] in
            self?.settingsController.showWindow()
        }
        menuBar.onQuit = {
            NSApp.terminate(nil)
        }

        // 配置 Fn 键监听
        fnMonitor.onFnDown = { [weak self] in self?.startRecording() }
        fnMonitor.onFnUp = { [weak self] in self?.stopRecording() }

        if fnMonitor.start() {
            NSLog("[VoiceInput] Fn 键监听启动成功")
        } else {
            NSLog("[VoiceInput] Fn 键监听启动失败，请授予辅助功能权限后重启应用")
        }

        // 配置音频引擎回调
        audioEngine.onAudioLevel = { [weak self] level in
            self?.floatingPanel.updateLevel(level)
        }
        audioEngine.onAudioBuffer = { [weak self] buffer in
            self?.speechRecognizer.appendBuffer(buffer)
        }

        // 配置语音识别回调
        speechRecognizer.onTranscription = { [weak self] text, isFinal in
            guard let self, self.isRecording else { return }
            self.currentTranscription = text
            self.floatingPanel.updateText(text)
        }
        speechRecognizer.onError = { error in
            print("[SpeechRecognizer] 错误: \(error.localizedDescription)")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        fnMonitor.stop()
        audioEngine.stop()
    }

    // MARK: - 录音流程

    private func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        currentTranscription = ""

        menuBar.setRecording(true)
        floatingPanel.show()

        speechRecognizer.startStreaming()

        do {
            try audioEngine.start()
        } catch {
            print("[AudioEngine] 启动失败: \(error.localizedDescription)")
            isRecording = false
            menuBar.setRecording(false)
            floatingPanel.hide()
        }
    }

    private func stopRecording() {
        guard isRecording else { return }
        isRecording = false

        audioEngine.stop()
        menuBar.setRecording(false)

        // 异步等待识别器处理完最后的音频（最多 1.5 秒）
        speechRecognizer.stopStreamingAsync { [weak self] result in
            guard let self else { return }
            let finalText = result ?? self.currentTranscription

            guard !finalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                self.floatingPanel.hide()
                return
            }
            self.injectText(finalText)
        }
    }

    private func injectText(_ finalText: String) {
        let llmEnabled = UserDefaults.standard.bool(forKey: "llmEnabled")
        let config = loadLLMConfig()

        if llmEnabled && config.isConfigured {
            // LLM 纠错流程
            floatingPanel.showStatus("Refining...")
            llmRefiner.refine(finalText, config: config) { [weak self] result in
                guard let self else { return }
                let refined: String
                switch result {
                case .success(let text): refined = text
                case .failure(let error):
                    print("[LLMRefiner] 纠错失败: \(error.localizedDescription)")
                    refined = finalText   // 降级使用原始文本
                }
                self.floatingPanel.resetTextStyle()
                self.floatingPanel.updateText(refined)
                // 短暂展示纠错结果后注入
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    self.floatingPanel.hide {
                        self.textInjector.inject(refined)
                    }
                }
            }
        } else {
            // 直接注入
            floatingPanel.hide { [weak self] in
                self?.textInjector.inject(finalText)
            }
        }
    }

    // MARK: - 工具方法

    private func loadLLMConfig() -> LLMRefiner.Config {
        let defaults = UserDefaults.standard
        return LLMRefiner.Config(
            baseURL: defaults.string(forKey: "llmBaseURL") ?? "",
            apiKey: defaults.string(forKey: "llmAPIKey") ?? "",
            model: defaults.string(forKey: "llmModel") ?? ""
        )
    }

    private func requestMicrophonePermission() {
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            if !granted {
                print("[AppDelegate] 麦克风权限未授予")
            }
        }
    }
}
