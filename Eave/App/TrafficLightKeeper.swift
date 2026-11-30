import AppKit
import ObjectiveC.runtime

/// Aligns native macOS traffic lights vertically within a custom frameless titlebar strip
/// without attaching an `NSToolbar` (which inflates window corner radius on macOS 26 Tahoe)
/// and keeps them aligned across resize, focus, miniaturize, and fullscreen transitions.
@MainActor
final class TrafficLightKeeper: NSObject {
    private static var associatedObjectKey: UInt8 = 0

    private weak var window: NSWindow?
    private let headerHeight: CGFloat
    private let leftInset: CGFloat
    private var isApplying = false

    private init(window: NSWindow, headerHeight: CGFloat, leftInset: CGFloat) {
        self.window = window
        self.headerHeight = headerHeight
        self.leftInset = leftInset
        super.init()

        let nc = NotificationCenter.default
        let windowNotifications: [Notification.Name] = [
            NSWindow.didResizeNotification,
            NSWindow.didEndLiveResizeNotification,
            NSWindow.didBecomeKeyNotification,
            NSWindow.didResignKeyNotification,
            NSWindow.didExitFullScreenNotification,
            NSWindow.didDeminiaturizeNotification,
        ]
        for name in windowNotifications {
            nc.addObserver(self, selector: #selector(handleNotification(_:)), name: name, object: window)
        }

        if let container = window.standardWindowButton(.closeButton)?.superview?.superview {
            container.postsFrameChangedNotifications = true
            nc.addObserver(
                self,
                selector: #selector(handleNotification(_:)),
                name: NSView.frameDidChangeNotification,
                object: container
            )
        }

        realign()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func handleNotification(_ note: Notification) {
        realign()
    }

    @discardableResult
    static func install(on window: NSWindow, headerHeight: CGFloat, leftInset: CGFloat) -> Bool {
        guard window.styleMask.contains(.titled),
              window.standardWindowButton(.closeButton) != nil
        else {
            return false
        }
        if let existing = objc_getAssociatedObject(window, &associatedObjectKey) as? TrafficLightKeeper {
            existing.realign()
            return true
        }
        let keeper = TrafficLightKeeper(window: window, headerHeight: headerHeight, leftInset: leftInset)
        objc_setAssociatedObject(window, &associatedObjectKey, keeper, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return true
    }

    func realign() {
        guard !isApplying, let window else { return }
        isApplying = true
        defer { isApplying = false }
        Self.align(window: window, headerHeight: headerHeight, leftInset: leftInset)
    }

    @discardableResult
    static func align(window: NSWindow, headerHeight: CGFloat, leftInset: CGFloat) -> Bool {
        guard window.styleMask.contains(.titled),
              !window.styleMask.contains(.fullScreen),
              let closeBtn = window.standardWindowButton(.closeButton),
              let miniBtn = window.standardWindowButton(.miniaturizeButton),
              let zoomBtn = window.standardWindowButton(.zoomButton),
              let titlebarView = closeBtn.superview,
              let container = titlebarView.superview,
              let themeFrame = container.superview
        else {
            return false
        }

        var cFrame = container.frame
        let tfBounds = themeFrame.bounds
        let closeFrame = closeBtn.frame
        guard cFrame.height > 0, closeFrame.height > 0 else { return false }

        let targetOriginY = tfBounds.height - headerHeight
        if abs(cFrame.origin.y - targetOriginY) > 0.5 || abs(cFrame.height - headerHeight) > 0.5 {
            cFrame.origin.y = targetOriginY
            cFrame.size.height = headerHeight
            container.frame = cFrame
        }

        let tbBounds = titlebarView.bounds
        let topInset = ((headerHeight - closeFrame.height) / 2.0).rounded()
        let targetY = (tbBounds.height - topInset - closeFrame.height).rounded()
        let rawPitch = miniBtn.frame.origin.x - closeFrame.origin.x
        let pitch: CGFloat = rawPitch > 0 ? rawPitch : 20.0

        for (index, button) in [closeBtn, miniBtn, zoomBtn].enumerated() {
            var bf = button.frame
            let targetX = leftInset + pitch * CGFloat(index)
            if abs(bf.origin.x - targetX) > 0.5 || abs(bf.origin.y - targetY) > 0.5 {
                bf.origin.x = targetX
                bf.origin.y = targetY
                button.frame = bf
            }
        }
        return true
    }
}
