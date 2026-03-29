import AppKit
import CoreGraphics

/// 全局监听右 Option 键按下/松开，通过 CGEvent tap 实现
final class FnKeyMonitor {
    var onFnDown: (() -> Void)?
    var onFnUp: (() -> Void)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var keyHeld = false

    // 右 Option 键的标志位：NX_DEVICERALTKEYMASK = 0x40
    private static let rightOptionMask = CGEventFlags(rawValue: UInt64(NX_DEVICERALTKEYMASK))
    // Option 修饰键总标志
    private static let optionMask = CGEventFlags.maskAlternate

    func start() -> Bool {
        let eventMask: CGEventMask = 1 << CGEventType.flagsChanged.rawValue

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: { _, _, event, refcon in
                let monitor = Unmanaged<FnKeyMonitor>.fromOpaque(refcon!).takeUnretainedValue()
                return monitor.handleEvent(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            NSLog("[KeyMonitor] 无法创建 CGEvent tap，请检查辅助功能权限")
            return false
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        NSLog("[KeyMonitor] 右 Option 键监听已启动")
        return true
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        keyHeld = false
    }

    private func handleEvent(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let flags = event.flags
        // 检测右 Option 键：同时存在 Option 总标志和右侧设备标志
        let rightOptNow = flags.contains(Self.optionMask) && flags.contains(Self.rightOptionMask)

        if rightOptNow && !keyHeld {
            // 右 Option 刚按下，且没有其他修饰键同时按着
            let otherModifiers: CGEventFlags = [.maskShift, .maskControl, .maskCommand]
            let hasOtherMods = flags.rawValue & otherModifiers.rawValue != 0
            if hasOtherMods {
                return Unmanaged.passUnretained(event)
            }
            keyHeld = true
            NSLog("[KeyMonitor] 右 Option 按下")
            DispatchQueue.main.async { self.onFnDown?() }
            return nil   // 吞噬事件
        } else if !rightOptNow && keyHeld {
            keyHeld = false
            NSLog("[KeyMonitor] 右 Option 松开")
            DispatchQueue.main.async { self.onFnUp?() }
            return nil
        }

        return Unmanaged.passUnretained(event)
    }

    /// 检查并请求辅助功能权限
    static func ensureAccessibility() {
        let trusted = AXIsProcessTrustedWithOptions(
            [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        )
        if !trusted {
            NSLog("[KeyMonitor] 正在请求辅助功能权限...")
        }
    }
}
