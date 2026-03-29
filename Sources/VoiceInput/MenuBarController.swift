import AppKit

/// 菜单栏控制器：状态图标 + 菜单
final class MenuBarController {
    var onLanguageChanged: ((String) -> Void)?
    var onLLMToggled: ((Bool) -> Void)?
    var onOpenSettings: (() -> Void)?
    var onQuit: (() -> Void)?

    private var statusItem: NSStatusItem!
    private var llmEnabledItem: NSMenuItem!

    // 支持的语言列表
    private let languages: [(id: String, name: String)] = [
        ("zh-CN", "简体中文"),
        ("zh-TW", "繁體中文"),
        ("en-US", "English"),
        ("ja-JP", "日本語"),
        ("ko-KR", "한국어"),
    ]

    func setup() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: "Voice Input")
            button.image?.size = NSSize(width: 16, height: 16)
        }

        statusItem.menu = buildMenu()
    }

    /// 更新图标状态
    func setRecording(_ recording: Bool) {
        let symbolName = recording ? "mic.fill" : "mic.fill"
        statusItem.button?.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        statusItem.button?.image?.size = NSSize(width: 16, height: 16)

        if recording {
            statusItem.button?.appearsDisabled = false
            // 录音时用强调色
            statusItem.button?.contentTintColor = .systemRed
        } else {
            statusItem.button?.contentTintColor = nil
        }
    }

    // MARK: - 菜单构建

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        // -- 语言子菜单 --
        let langMenu = NSMenu()
        let currentLang = UserDefaults.standard.string(forKey: "selectedLanguage") ?? "zh-CN"

        for lang in languages {
            let item = NSMenuItem(title: lang.name, action: #selector(languageSelected(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = lang.id
            item.state = lang.id == currentLang ? .on : .off
            langMenu.addItem(item)
        }

        let langItem = NSMenuItem(title: "Language", action: nil, keyEquivalent: "")
        langItem.submenu = langMenu
        menu.addItem(langItem)

        menu.addItem(.separator())

        // -- LLM 子菜单 --
        let llmMenu = NSMenu()

        let llmEnabled = UserDefaults.standard.bool(forKey: "llmEnabled")
        llmEnabledItem = NSMenuItem(title: "Enabled", action: #selector(toggleLLM(_:)), keyEquivalent: "")
        llmEnabledItem.target = self
        llmEnabledItem.state = llmEnabled ? .on : .off
        llmMenu.addItem(llmEnabledItem)

        llmMenu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettings(_:)), keyEquivalent: ",")
        settingsItem.target = self
        llmMenu.addItem(settingsItem)

        let llmItem = NSMenuItem(title: "LLM Refinement", action: nil, keyEquivalent: "")
        llmItem.submenu = llmMenu
        menu.addItem(llmItem)

        menu.addItem(.separator())

        // -- 退出 --
        let quitItem = NSMenuItem(title: "Quit Voice Input", action: #selector(quitApp(_:)), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    // MARK: - 动作

    @objc private func languageSelected(_ sender: NSMenuItem) {
        guard let langID = sender.representedObject as? String else { return }
        UserDefaults.standard.set(langID, forKey: "selectedLanguage")
        onLanguageChanged?(langID)

        // 更新勾选状态
        if let menu = sender.menu {
            for item in menu.items {
                item.state = (item.representedObject as? String) == langID ? .on : .off
            }
        }
    }

    @objc private func toggleLLM(_ sender: NSMenuItem) {
        let newState = sender.state == .off
        sender.state = newState ? .on : .off
        UserDefaults.standard.set(newState, forKey: "llmEnabled")
        onLLMToggled?(newState)
    }

    @objc private func openSettings(_ sender: NSMenuItem) {
        onOpenSettings?()
    }

    @objc private func quitApp(_ sender: NSMenuItem) {
        onQuit?()
    }
}
