import AppKit

/// LLM 设置窗口
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private var baseURLField: NSTextField!
    private var apiKeyField: NSSecureTextField!
    private var modelField: NSTextField!
    private var testButton: NSButton!
    private var saveButton: NSButton!
    private var statusLabel: NSTextField!

    var onSave: ((LLMRefiner.Config) -> Void)?

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 260),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "LLM Settings"
        window.center()
        window.isReleasedWhenClosed = false
        self.init(window: window)
        window.delegate = self
        buildUI()
        loadConfig()
    }

    func showWindow() {
        loadConfig()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - UI 构建

    private func buildUI() {
        guard let contentView = window?.contentView else { return }

        let pad: CGFloat = 20
        let labelW: CGFloat = 100
        let fieldH: CGFloat = 24
        var y: CGFloat = 210

        func addRow(label: String, isSecure: Bool = false) -> NSTextField {
            let lbl = NSTextField(labelWithString: label)
            lbl.frame = NSRect(x: pad, y: y, width: labelW, height: fieldH)
            lbl.alignment = .right
            lbl.font = .systemFont(ofSize: 13)
            contentView.addSubview(lbl)

            let field: NSTextField
            if isSecure {
                field = NSSecureTextField(frame: NSRect(x: pad + labelW + 8, y: y, width: 320, height: fieldH))
            } else {
                field = NSTextField(frame: NSRect(x: pad + labelW + 8, y: y, width: 320, height: fieldH))
            }
            field.font = .systemFont(ofSize: 13)
            field.placeholderString = label == "API Base URL" ? "https://api.openai.com/v1" : ""
            contentView.addSubview(field)

            y -= 40
            return field
        }

        baseURLField = addRow(label: "API Base URL")
        apiKeyField = addRow(label: "API Key", isSecure: true) as? NSSecureTextField ?? NSSecureTextField()
        modelField = addRow(label: "Model")

        // 按钮行
        y -= 4

        testButton = NSButton(title: "Test", target: self, action: #selector(testTapped))
        testButton.frame = NSRect(x: pad + labelW + 8, y: y, width: 80, height: 30)
        testButton.bezelStyle = .rounded
        contentView.addSubview(testButton)

        saveButton = NSButton(title: "Save", target: self, action: #selector(saveTapped))
        saveButton.frame = NSRect(x: pad + labelW + 96, y: y, width: 80, height: 30)
        saveButton.bezelStyle = .rounded
        saveButton.keyEquivalent = "\r"
        contentView.addSubview(saveButton)

        statusLabel = NSTextField(labelWithString: "")
        statusLabel.frame = NSRect(x: pad + labelW + 184, y: y + 5, width: 150, height: fieldH)
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        contentView.addSubview(statusLabel)
    }

    // MARK: - 操作

    @objc private func testTapped() {
        let config = currentConfig()
        guard config.isConfigured else {
            statusLabel.stringValue = "请填写所有字段"
            statusLabel.textColor = .systemOrange
            return
        }

        statusLabel.stringValue = "Testing..."
        statusLabel.textColor = .secondaryLabelColor
        testButton.isEnabled = false

        LLMRefiner().testConnection(config: config) { [weak self] result in
            self?.testButton.isEnabled = true
            switch result {
            case .success:
                self?.statusLabel.stringValue = "连接成功"
                self?.statusLabel.textColor = .systemGreen
            case .failure(let error):
                self?.statusLabel.stringValue = "失败: \(error.localizedDescription)"
                self?.statusLabel.textColor = .systemRed
            }
        }
    }

    @objc private func saveTapped() {
        let config = currentConfig()
        let defaults = UserDefaults.standard
        defaults.set(config.baseURL, forKey: "llmBaseURL")
        defaults.set(config.apiKey, forKey: "llmAPIKey")
        defaults.set(config.model, forKey: "llmModel")
        onSave?(config)

        statusLabel.stringValue = "已保存"
        statusLabel.textColor = .systemGreen
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.window?.close()
        }
    }

    // MARK: - 配置读写

    private func currentConfig() -> LLMRefiner.Config {
        LLMRefiner.Config(
            baseURL: baseURLField.stringValue.trimmingCharacters(in: .whitespaces),
            apiKey: apiKeyField.stringValue,
            model: modelField.stringValue.trimmingCharacters(in: .whitespaces)
        )
    }

    private func loadConfig() {
        let defaults = UserDefaults.standard
        baseURLField.stringValue = defaults.string(forKey: "llmBaseURL") ?? ""
        apiKeyField.stringValue = defaults.string(forKey: "llmAPIKey") ?? ""
        modelField.stringValue = defaults.string(forKey: "llmModel") ?? ""
        statusLabel.stringValue = ""
    }
}
