import AppKit
import SwiftUI

/// Opens the panel when the mouse enters the notch and closes it when the mouse leaves, unless it is pinned.
/// Uses a short timer on the mouse position, so it needs no Accessibility or Input Monitoring permission.
@MainActor
final class NotchController {
    private let model: AppModel
    private let panel = NotchPanel()
    private var timer: Timer?
    private var lastInside = Date.distantPast
    private var hoverStart: Date?
    private var geometry: NotchGeometry?

    private let panelWidth: CGFloat = 864 // 820 for the content plus a flare on each side
    /// Fits the corner row, collections or selection bar, chips and cards.
    private let panelHeight: CGFloat = 312

    init(model: AppModel) {
        self.model = model
        model.onClose = { [weak self] in self?.hide() }
        let root = NotchRootView(model: model, topInset: 0)
        let host = NSHostingView(rootView: root)
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = host
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    var isOpen: Bool { panel.isVisible }

    func show() {
        guard let screen = screenUnderMouse() else { return }
        let geo = NotchGeometry(screen: screen)
        geometry = geo
        let frame = geo.panelFrame(width: panelWidth, height: panelHeight)
        panel.setFrame(frame, display: true)
        if let host = panel.contentView as? NSHostingView<NotchRootView> {
            host.rootView = NotchRootView(model: model, topInset: geo.contentTopInset, notchWidth: geo.notch.width)
        }
        model.noteOpened()
        panel.orderFrontRegardless()
        panel.makeKey()
        lastInside = Date()
    }

    func hide() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
    }

    private func tick() {
        let mouse = NSEvent.mouseLocation
        if !panel.isVisible {
            guard let screen = screenUnderMouse() else { return }
            let geo = NotchGeometry(screen: screen)
            if geo.hoverZone.contains(mouse) {
                if hoverStart == nil { hoverStart = Date() }
                if let start = hoverStart, Date().timeIntervalSince(start) >= NotchSettings.hoverDelay {
                    hoverStart = nil
                    show()
                }
            } else {
                hoverStart = nil
            }
            return
        }
        if model.pinned { lastInside = Date(); return }
        if panel.frame.insetBy(dx: -30, dy: -30).contains(mouse) {
            lastInside = Date()
        } else if Date().timeIntervalSince(lastInside) > 0.45, !model.isEditing {
            hide()
        }
    }

    private func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }
}
