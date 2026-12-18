import AppKit
import Observation
import SwiftUI

/// Borderless, non-activating floating panel anchored seamlessly over the primary MacBook notch.
final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        // Float above the menu bar / status window layer without interrupting active apps.
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 2)
        // Deliberately omit `.stationary`: combining `.stationary` with `.canJoinAllSpaces` on an
        // ordered-out NSPanel can cause SkyLight to pin its CGWindowID to a stale Space across sleep/wake.
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        animationBehavior = .none
    }
}

/// Manages the lifecycle, screen geometry, hit-test pass-through, and SwiftUI hosting of the Notch panel.
@MainActor
final class NotchPanelController {
    private static let canvasWidth: CGFloat = 620
    private static let canvasHeight: CGFloat = 250

    private let stateMachine: NotchStateMachine
    private let panel: NotchPanel
    private var screenObserver: Any?
    private var spaceObserver: Any?
    /// While the panel accepts mouse events, pointer moves inside it are delivered to Eave itself and
    /// never reach the global monitor. This short poll keeps hit-testing current so the panel can
    /// return to pass-through as soon as the pointer leaves the visible wings.
    private var interactivePollTimer: Timer?

    private(set) var geometry: NotchGeometry
    private(set) var isFullScreenSuppressed: Bool = false

    var onGeometryChanged: ((NotchGeometry) -> Void)?

    init<Content: View>(stateMachine: NotchStateMachine, @ViewBuilder content: () -> Content) {
        self.stateMachine = stateMachine
        self.geometry = NotchGeometryResolver.currentGeometry()

        let frame = Self.panelFrame(for: geometry)
        self.panel = NotchPanel(contentRect: frame)

        let hosting = NSHostingView(rootView: content())
        hosting.frame = NSRect(origin: .zero, size: frame.size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting

        isFullScreenSuppressed = NotchGeometryResolver.isFullScreenActive(on: NotchGeometryResolver.preferredScreen())
        observeDisplayAndSpaceChanges()
        if !isFullScreenSuppressed {
            panel.orderFrontRegardless()
        }
        updateMouseInteractivity()
    }

    func tearDown() {
        stopInteractivePoll()
        if let obs = screenObserver {
            NotificationCenter.default.removeObserver(obs)
            screenObserver = nil
        }
        if let obs = spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            spaceObserver = nil
        }
        panel.orderOut(nil)
    }

    func refreshGeometry() {
        let updated = NotchGeometryResolver.currentGeometry()
        geometry = updated
        let frame = Self.panelFrame(for: updated)
        if !Self.framesMatch(panel.frame, frame) {
            panel.setFrame(frame, display: true)
        }
        let wasSuppressed = isFullScreenSuppressed
        isFullScreenSuppressed = NotchGeometryResolver.isFullScreenActive(on: NotchGeometryResolver.preferredScreen())
        if isFullScreenSuppressed != wasSuppressed {
            // Don't draw wings over full-screen video, games, or presentations.
            if isFullScreenSuppressed {
                panel.orderOut(nil)
            } else {
                panel.orderFrontRegardless()
            }
        }
        onGeometryChanged?(updated)
        updateMouseInteractivity()
    }

    /// Updates pass-through hit-testing so the Notch panel never blocks menu bar clicks when idle
    /// or when the pointer is outside the active rendered surface.
    func handleGlobalPointerMove(to point: CGPoint) {
        let activeRect = activeHitRect()
        let inside = activeRect.contains(point)

        let shouldIgnore: Bool
        if isFullScreenSuppressed {
            panel.ignoresMouseEvents = true
            stopInteractivePoll()
            return
        }
        switch stateMachine.state {
        case .idle:
            shouldIgnore = true
        case .ambient:
            shouldIgnore = !inside
        case .peek:
            shouldIgnore = !inside
            if inside != stateMachine.isHovering {
                stateMachine.setHovering(inside)
            }
        }

        if panel.ignoresMouseEvents != shouldIgnore {
            panel.ignoresMouseEvents = shouldIgnore
        }
        if shouldIgnore {
            stopInteractivePoll()
        } else {
            startInteractivePollIfNeeded()
        }
    }

    private func startInteractivePollIfNeeded() {
        guard interactivePollTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleGlobalPointerMove(to: NSEvent.mouseLocation)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        interactivePollTimer = timer
    }

    private func stopInteractivePoll() {
        interactivePollTimer?.invalidate()
        interactivePollTimer = nil
    }

    func updateMouseInteractivity() {
        let point = NSEvent.mouseLocation
        handleGlobalPointerMove(to: point)
    }

    func isPointInsideActiveSurface(_ point: CGPoint) -> Bool {
        activeHitRect().contains(point)
    }

    // MARK: - Frame Calculations

    private static func framesMatch(_ lhs: NSRect, _ rhs: NSRect, tolerance: CGFloat = 0.5) -> Bool {
        abs(lhs.origin.x - rhs.origin.x) <= tolerance
            && abs(lhs.origin.y - rhs.origin.y) <= tolerance
            && abs(lhs.size.width - rhs.size.width) <= tolerance
            && abs(lhs.size.height - rhs.size.height) <= tolerance
    }

    private static func panelFrame(for geometry: NotchGeometry) -> NSRect {
        let topY = geometry.isPhysicalNotch
            ? geometry.screenFrame.maxY
            : geometry.notchRect.maxY + 2
        return NSRect(
            x: geometry.notchRect.midX - canvasWidth / 2,
            y: topY - canvasHeight,
            width: canvasWidth,
            height: canvasHeight
        )
    }

    /// Exact screen-space bounding box derived from shared `NotchSurfaceMetrics`,
    /// with a small hover hysteresis cushion on expanded states to eliminate edge flicker.
    private func activeHitRect() -> CGRect {
        let metrics = NotchSurfaceMetrics.resolve(for: stateMachine.state, geometry: geometry)
        guard metrics.isVisible else { return .zero }

        let topY = geometry.isPhysicalNotch ? geometry.screenFrame.maxY : geometry.notchRect.maxY
        let centerX = geometry.notchRect.midX

        let extraPadding: CGFloat = 3
        let w = metrics.width + extraPadding * 2
        let h = metrics.height + extraPadding
        return CGRect(x: centerX - w / 2, y: topY - h, width: w, height: h)
    }

    private func observeDisplayAndSpaceChanges() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshGeometry()
            }
        }

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshGeometry()
            }
        }
    }
}
