import AppKit

/// 5 根竖条波形视图，由实时 RMS 电平驱动
final class WaveformView: NSView {
    // 各竖条权重：中间高两侧低
    private let weights: [Float] = [0.5, 0.8, 1.0, 0.75, 0.55]
    // 平滑后的各竖条值
    private var smoothed: [Float] = [0, 0, 0, 0, 0]

    private let barWidth: CGFloat = 6
    private let barGap: CGFloat = 2
    private let minBarHeight: CGFloat = 3
    private let maxBarHeight: CGFloat = 18
    private let barCornerRadius: CGFloat = 3

    private var displayTimer: Timer?

    // 当前原始电平（由外部设置）
    private var rawLevel: Float = 0

    override var isFlipped: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    func startAnimating() {
        displayTimer?.invalidate()
        displayTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func stopAnimating() {
        displayTimer?.invalidate()
        displayTimer = nil
        rawLevel = 0
        smoothed = [0, 0, 0, 0, 0]
        needsDisplay = true
    }

    /// 设置当前电平（0~1），由 AudioEngine 回调驱动
    func setLevel(_ level: Float) {
        rawLevel = level
    }

    // MARK: - 动画帧

    private func tick() {
        for i in 0..<5 {
            // 目标值 = 电平 x 权重 + 随机抖动 ±4%
            let jitter = Float.random(in: -0.04...0.04)
            let target = min(max(rawLevel * weights[i] + jitter, 0), 1)

            // 包络平滑：attack 40%, release 15%
            if target > smoothed[i] {
                smoothed[i] = smoothed[i] * 0.6 + target * 0.4
            } else {
                smoothed[i] = smoothed[i] * 0.85 + target * 0.15
            }
        }
        needsDisplay = true
    }

    // MARK: - 绘制

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        let totalWidth = barWidth * 5 + barGap * 4
        let offsetX = (bounds.width - totalWidth) / 2
        let centerY = bounds.height / 2

        for i in 0..<5 {
            let value = CGFloat(smoothed[i])
            let height = max(minBarHeight, minBarHeight + (maxBarHeight - minBarHeight) * value)
            let x = offsetX + CGFloat(i) * (barWidth + barGap)
            let y = centerY - height / 2

            let rect = CGRect(x: x, y: y, width: barWidth, height: height)
            let path = NSBezierPath(roundedRect: rect, xRadius: barCornerRadius, yRadius: barCornerRadius)

            // 白色，亮度随高度渐变
            let alpha = 0.6 + 0.4 * value
            ctx.setFillColor(NSColor.white.withAlphaComponent(alpha).cgColor)
            path.fill()
        }
    }
}
