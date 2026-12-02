import AppKit

/// 屏幕下方短暂出现的提示（全局复用单个 NSPanel，避免动画期销毁窗口导致野指针）
enum Toast {
    private static var panel: NSPanel?
    private static var bgView: NSView?
    private static var textLabel: NSTextField?
    private static var hideWork: DispatchWorkItem?
    private static var generation: UInt64 = 0

    static func show(_ message: String, duration: TimeInterval = 1.8) {
        if !Thread.isMainThread {
            DispatchQueue.main.async { show(message, duration: duration) }
            return
        }
        hideWork?.cancel()
        hideWork = nil
        generation &+= 1
        let gen = generation

        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first else {
            return
        }

        let (p, bg, label) = ensurePanel()
        label.stringValue = message
        let size = label.fittingSize
        let w = size.width + 36, h = size.height + 20
        let frame = CGRect(x: screen.frame.midX - w / 2, y: screen.visibleFrame.minY + 90, width: w, height: h)

        bg.frame = CGRect(origin: .zero, size: frame.size)
        bg.layer?.cornerRadius = min(h / 2, 16)
        label.frame = CGRect(x: 18, y: (h - size.height) / 2, width: size.width, height: size.height)
        p.setFrame(frame, display: true)

        if !p.isVisible { p.alphaValue = 0 }
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            p.animator().alphaValue = 1
        }

        let work = DispatchWorkItem {
            guard generation == gen else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                p.animator().alphaValue = 0
            }, completionHandler: {
                guard generation == gen else { return }
                p.orderOut(nil)
            })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    private static func ensurePanel() -> (NSPanel, NSView, NSTextField) {
        if let p = panel, let bg = bgView, let label = textLabel {
            return (p, bg, label)
        }
        let p = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 120, height: 40),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let bg = NSView(frame: CGRect(x: 0, y: 0, width: 120, height: 40))
        bg.wantsLayer = true
        bg.layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.9).cgColor

        let label = NSTextField(labelWithString: "")
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .white
        label.maximumNumberOfLines = 3
        label.preferredMaxLayoutWidth = 520
        bg.addSubview(label)
        p.contentView = bg

        panel = p
        bgView = bg
        textLabel = label
        return (p, bg, label)
    }
}
