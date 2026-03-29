import AppKit
import Carbon

/// 将文字注入当前聚焦的输入框：剪贴板 + Cmd+V，处理 CJK 输入法兼容
final class TextInjector {

    func inject(_ text: String, completion: (() -> Void)? = nil) {
        let pasteboard = NSPasteboard.general

        // 1) 保存原剪贴板内容
        let savedItems = saveClipboard(pasteboard)
        let savedCount = pasteboard.changeCount

        // 2) 写入待注入文本
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        // 3) 检测并处理 CJK 输入法
        let originalSource = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
        let wasCJK = isCJKSource(originalSource)
        if wasCJK {
            switchToASCIISource()
            // 给输入法切换一点时间
            usleep(50_000)
        }

        // 4) 模拟 Cmd+V
        simulatePaste()

        // 5) 恢复输入法和剪贴板
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if wasCJK, let src = originalSource {
                TISSelectInputSource(src)
            }

            // 恢复剪贴板（仅当没有被其他程序修改时）
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                if pasteboard.changeCount == savedCount + 1 {
                    self.restoreClipboard(pasteboard, items: savedItems)
                }
                completion?()
            }
        }
    }

    // MARK: - CJK 输入法检测

    private func isCJKSource(_ source: TISInputSource?) -> Bool {
        guard let source else { return false }
        guard let idPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return false }
        let sourceID = Unmanaged<CFString>.fromOpaque(idPtr).takeUnretainedValue() as String
        let cjkMarkers = ["Chinese", "Japanese", "Korean", "Pinyin", "Wubi",
                          "Cangjie", "Zhuyin", "Romaji", "Hangul",
                          "SCIM", "Sogou", "Baidu", "QQ", "Rime"]
        return cjkMarkers.contains(where: { sourceID.localizedCaseInsensitiveContains($0) })
    }

    private func switchToASCIISource() {
        let criteria = [
            kTISPropertyInputSourceCategory!: kTISCategoryKeyboardInputSource!,
            kTISPropertyInputSourceIsEnabled!: true
        ] as CFDictionary

        guard let list = TISCreateInputSourceList(criteria, false)?.takeRetainedValue() as? [TISInputSource] else { return }

        // 优先找 ABC，再找 US
        let preferred = ["com.apple.keylayout.ABC", "com.apple.keylayout.US"]
        for targetID in preferred {
            for source in list {
                guard let idPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { continue }
                let sid = Unmanaged<CFString>.fromOpaque(idPtr).takeUnretainedValue() as String
                if sid == targetID {
                    TISSelectInputSource(source)
                    return
                }
            }
        }
    }

    // MARK: - 模拟按键

    private func simulatePaste() {
        let vKeyCode: CGKeyCode = 0x09   // V 键
        let source = CGEventSource(stateID: .hidSystemState)

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false) else { return }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    // MARK: - 剪贴板保存/恢复

    private struct ClipboardItem {
        let types: [NSPasteboard.PasteboardType]
        let data: [NSPasteboard.PasteboardType: Data]
    }

    private func saveClipboard(_ pb: NSPasteboard) -> [ClipboardItem] {
        guard let items = pb.pasteboardItems else { return [] }
        return items.map { item in
            var dict = [NSPasteboard.PasteboardType: Data]()
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type] = data
                }
            }
            return ClipboardItem(types: item.types, data: dict)
        }
    }

    private func restoreClipboard(_ pb: NSPasteboard, items: [ClipboardItem]) {
        pb.clearContents()
        guard !items.isEmpty else { return }

        let pasteItems = items.map { item -> NSPasteboardItem in
            let pi = NSPasteboardItem()
            for type in item.types {
                if let data = item.data[type] {
                    pi.setData(data, forType: type)
                }
            }
            return pi
        }
        pb.writeObjects(pasteItems)
    }
}
