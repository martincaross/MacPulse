import AppKit
import SwiftUI

@MainActor
final class FloatingWidgetController: NSObject, NSWindowDelegate {
    private static let originXKey = "com.macpulse.widgetOriginX"
    private static let originYKey = "com.macpulse.widgetOriginY"

    static let compactSize = NSSize(width: 296, height: 146)
    static let expandedSize = NSSize(width: 316, height: 308)

    private var panel: NSPanel?
    var onOpenDashboard: (() -> Void)?

    private(set) var isVisible: Bool = false
    private(set) var isExpanded: Bool = false
    private(set) var isPinnedOnTop: Bool = true

    func configure(viewModel: MonitorViewModel) {
        if panel != nil { return }

        let initialSize = isExpanded ? Self.expandedSize : Self.compactSize
        let origin = loadInitialOrigin(for: initialSize)
        let frame = NSRect(origin: origin, size: initialSize)

        let hud = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        hud.isOpaque = false
        hud.backgroundColor = .clear
        hud.hasShadow = true
        hud.isMovableByWindowBackground = true
        hud.hidesOnDeactivate = false
        hud.level = isPinnedOnTop ? .floating : .normal
        hud.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hud.isReleasedWhenClosed = false
        hud.delegate = self

        let hosting = NSHostingView(rootView: CompactWidgetView(viewModel: viewModel))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hud.contentView = hosting

        self.panel = hud
    }

    func show(viewModel: MonitorViewModel) {
        configure(viewModel: viewModel)
        guard let panel else { return }
        applySize(expanded: isExpanded, animated: false)
        panel.level = isPinnedOnTop ? .floating : .normal
        panel.orderFrontRegardless()
        isVisible = true
    }

    func hide() {
        saveOrigin()
        panel?.orderOut(nil)
        isVisible = false
    }

    func setExpanded(_ expanded: Bool) {
        isExpanded = expanded
        applySize(expanded: expanded, animated: true)
    }

    func setPinnedOnTop(_ pinned: Bool) {
        isPinnedOnTop = pinned
        panel?.level = pinned ? .floating : .normal
    }

    func openDashboard() {
        onOpenDashboard?()
    }

    func windowDidMove(_ notification: Notification) {
        saveOrigin()
    }

    private func applySize(expanded: Bool, animated: Bool) {
        guard let panel else { return }
        let targetSize = expanded ? Self.expandedSize : Self.compactSize
        var frame = panel.frame
        let topRightX = frame.maxX
        let topY = frame.maxY
        frame.size = targetSize
        frame.origin = NSPoint(x: topRightX - targetSize.width, y: topY - targetSize.height)

        // Keep widget inside visible screen bounds
        if let screen = panel.screen ?? NSScreen.main {
            let vis = screen.visibleFrame
            frame.origin.x = max(vis.minX + 8, min(frame.origin.x, vis.maxX - frame.size.width - 8))
            frame.origin.y = max(vis.minY + 8, min(frame.origin.y, vis.maxY - frame.size.height - 8))
        }

        panel.setFrame(frame, display: true, animate: animated)
        saveOrigin()
    }

    private func loadInitialOrigin(for size: NSSize) -> NSPoint {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.originXKey) != nil && defaults.object(forKey: Self.originYKey) != nil {
            let saved = NSPoint(
                x: defaults.double(forKey: Self.originXKey),
                y: defaults.double(forKey: Self.originYKey)
            )
            // Ensure saved coordinates are on an active screen
            let isOnScreen = NSScreen.screens.contains { screen in
                screen.visibleFrame.insetBy(dx: -40, dy: -40).contains(saved)
            }
            if isOnScreen {
                return saved
            }
        }

        if let vis = NSScreen.main?.visibleFrame {
            return NSPoint(
                x: vis.maxX - size.width - 20,
                y: vis.maxY - size.height - 20
            )
        }
        return NSPoint(x: 900, y: 600)
    }

    private func saveOrigin() {
        guard let origin = panel?.frame.origin else { return }
        UserDefaults.standard.set(Double(origin.x), forKey: Self.originXKey)
        UserDefaults.standard.set(Double(origin.y), forKey: Self.originYKey)
    }
}
