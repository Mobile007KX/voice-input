import AppKit
import QuartzCore

/// 录音时显示的无边框胶囊悬浮窗
final class FloatingPanel {
    private var panel: NSPanel?
    private let waveformView = WaveformView(frame: NSRect(x: 12, y: 12, width: 44, height: 32))
    private let textLabel = NSTextField(labelWithString: "")
    private var effectView: NSVisualEffectView!
    private var contentWidth: CGFloat = 0

    // 布局常量
    private let panelHeight: CGFloat = 36
    private let cornerRadius: CGFloat = 18
    private let waveformWidth: CGFloat = 36
    private let hPad: CGFloat = 14
    private let gap: CGFloat = 8
    private let minTextWidth: CGFloat = 160
    private let maxTextWidth: CGFloat = 560
    private let bottomMargin: CGFloat = 80

    // MARK: - 显示/隐藏

    func show() {
        if panel == nil { buildPanel() }
        guard let panel else { return }

        // 初始状态：缩放 + 透明
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        updateFrame(textWidth: minTextWidth, animated: false)

        // 内容层缩放动画
        if let layer = effectView.layer {
            let anim = CASpringAnimation(keyPath: "transform.scale")
            anim.fromValue = 0.82
            anim.toValue = 1.0
            anim.damping = 14
            anim.stiffness = 280
            anim.mass = 0.9
            anim.duration = 0.35
            layer.add(anim, forKey: "entry")
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            panel.animator().alphaValue = 1
        }

        waveformView.startAnimating()
    }

    func hide(completion: (() -> Void)? = nil) {
        guard let panel else { completion?(); return }

        waveformView.stopAnimating()

        // 缩放 + 淡出
        if let layer = effectView.layer {
            let anim = CABasicAnimation(keyPath: "transform.scale")
            anim.fromValue = 1.0
            anim.toValue = 0.85
            anim.duration = 0.22
            anim.timingFunction = CAMediaTimingFunction(name: .easeIn)
            anim.fillMode = .forwards
            anim.isRemovedOnCompletion = false
            layer.add(anim, forKey: "exit")
        }

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            panel.orderOut(nil)
            panel.alphaValue = 1
            self?.effectView.layer?.removeAllAnimations()
            self?.textLabel.stringValue = ""
            completion?()
        })
    }

    // MARK: - 更新

    func updateLevel(_ level: Float) {
        waveformView.setLevel(level)
    }

    func updateText(_ text: String) {
        textLabel.stringValue = text

        // 计算文字所需宽度
        let attrStr = NSAttributedString(string: text, attributes: [
            .font: textLabel.font!
        ])
        let needed = min(max(attrStr.size().width + 12, minTextWidth), maxTextWidth)

        updateFrame(textWidth: needed, animated: true)
    }

    /// 显示状态文本（如 "Refining..."）
    func showStatus(_ status: String) {
        textLabel.stringValue = status
        textLabel.textColor = .secondaryLabelColor
    }

    func resetTextStyle() {
        textLabel.textColor = .labelColor
    }

    // MARK: - 构建面板

    private func buildPanel() {
        let initWidth = hPad + waveformWidth + gap + minTextWidth + hPad
        let rect = NSRect(x: 0, y: 0, width: initWidth, height: panelHeight)

        let p = NSPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isMovableByWindowBackground = false

        // 毛玻璃背景
        let ev = NSVisualEffectView(frame: rect)
        ev.material = .hudWindow
        ev.state = .active
        ev.blendingMode = .behindWindow
        ev.wantsLayer = true
        ev.layer?.cornerRadius = cornerRadius
        ev.layer?.masksToBounds = true
        p.contentView = ev
        effectView = ev

        // 波形
        let waveH: CGFloat = 22
        waveformView.frame = NSRect(x: hPad, y: (panelHeight - waveH) / 2, width: waveformWidth, height: waveH)
        ev.addSubview(waveformView)

        // 文字标签 — 垂直居中，单行
        let labelX = hPad + waveformWidth + gap
        let labelH: CGFloat = 20
        let labelY = (panelHeight - labelH) / 2
        textLabel.frame = NSRect(x: labelX, y: labelY, width: minTextWidth, height: labelH)
        textLabel.font = .systemFont(ofSize: 15, weight: .medium)
        textLabel.textColor = .labelColor
        textLabel.backgroundColor = .clear
        textLabel.isBezeled = false
        textLabel.isEditable = false
        textLabel.isSelectable = false
        textLabel.lineBreakMode = .byTruncatingHead
        textLabel.maximumNumberOfLines = 1
        textLabel.usesSingleLineMode = true
        textLabel.cell?.truncatesLastVisibleLine = true
        textLabel.cell?.isScrollable = false
        ev.addSubview(textLabel)

        panel = p
    }

    // MARK: - 定位与尺寸

    private func updateFrame(textWidth: CGFloat, animated: Bool) {
        guard let panel, let screen = NSScreen.main else { return }

        let totalWidth = hPad + waveformWidth + gap + textWidth + hPad
        let x = (screen.frame.width - totalWidth) / 2 + screen.frame.origin.x
        let y = screen.frame.origin.y + bottomMargin
        let frame = NSRect(x: x, y: y, width: totalWidth, height: panelHeight)

        // 更新文字标签宽度（保持垂直居中）
        let labelX = hPad + waveformWidth + gap
        let labelH: CGFloat = 20
        let labelY = (panelHeight - labelH) / 2
        let labelFrame = NSRect(x: labelX, y: labelY, width: textWidth, height: labelH)

        if animated && abs(contentWidth - textWidth) > 2 {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.25
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                ctx.allowsImplicitAnimation = true
                panel.animator().setFrame(frame, display: true)
                textLabel.animator().frame = labelFrame
            }
        } else {
            panel.setFrame(frame, display: true)
            textLabel.frame = labelFrame
        }

        // 同步 effectView 尺寸
        effectView.frame = NSRect(origin: .zero, size: frame.size)

        contentWidth = textWidth
    }
}
