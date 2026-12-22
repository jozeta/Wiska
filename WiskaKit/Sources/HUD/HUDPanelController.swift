import AppKit
import Core
import SwiftUI

/// The notch capsule: a click-through panel above the menu bar that never takes focus.
/// The panel keeps a fixed frame while shown; the capsule glides inside it (`HUDModel.reveal`).
@MainActor
public final class HUDPanelController {
    static let contentSize = CGSize(width: NotchLayout.fallbackWidth, height: HUDView.height(expanded: true))

    private let model = HUDModel()
    let panel: NSPanel
    private var requested: HUDContent = .hidden
    /// Bumped by every show and hide, so a finished hide animation only orders the panel out
    /// if nothing has happened since (a quick hide → show must not cut short).
    private var generation = 0

    public init() {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.contentSize),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        let hosting = NSHostingView(rootView: HUDView(model: model))
        // The panel's size comes from NotchLayout only: long text truncates instead of widening it.
        hosting.sizingOptions = []
        panel.contentView = hosting
    }

    public var highlight: Highlight {
        get { model.highlight }
        set { model.highlight = newValue }
    }

    var revealForTesting: Double { model.reveal }

    /// `hideAfter`: wait before hiding, so a show arriving meanwhile (the second press of a
    /// double-tap) keeps the capsule up instead of making it blink.
    public func show(_ content: HUDContent, hideAfter delay: Duration = .zero) {
        guard content != requested else { return }
        let previous = requested
        requested = content
        generation += 1
        guard content != .hidden else {
            guard delay > .zero else { return hide() }
            let token = generation
            Task { [weak self] in
                try? await Task.sleep(for: delay)
                guard let self, self.generation == token else { return }
                self.hide()
            }
            return
        }
        if !panel.isVisible { place() }
        // Waveform frames update ~60×/s: only a change of kind (listening → transcribing) cross-fades.
        if Self.kind(model.content) == Self.kind(content) {
            model.content = content
        } else {
            withAnimation(.easeInOut(duration: 0.12)) { model.content = content }
        }
        let expanded = Self.expands(model.expanded, for: content, after: previous)
        if expanded != model.expanded {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { model.expanded = expanded }
        }
        if model.reveal < 1 {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { model.reveal = 1 }
        }
    }

    /// Another theme takes over: off screen at once, no animation.
    public func deactivate() {
        generation += 1
        requested = .hidden
        model.content = .hidden
        model.expanded = false
        model.reveal = 0
        panel.orderOut(nil)
    }

    private func place() {
        guard let screen = activeScreen() else { return }
        let placement = NotchLayout.placement(on: Self.layoutScreen(screen), referenceWidth: Self.referenceWidth,
                                              contentHeight: HUDView.height(expanded: true))
        model.insetTop = placement.contentInsetTop
        model.hasNotch = placement.hasNotch
        model.reveal = 0
        model.expanded = false
        panel.setFrame(placement.frame, display: false)
        panel.orderFrontRegardless()
    }

    private func hide() {
        let token = generation
        withAnimation(.easeIn(duration: 0.2)) {
            model.reveal = 0
        } completion: { [weak self] in
            guard let self, self.generation == token else { return }   // shown again meanwhile
            self.model.content = .hidden
            self.model.expanded = false
            self.panel.orderOut(nil)
        }
    }

    /// The capsule grows a row when the first words arrive and keeps it until it hides. Coming back
    /// from hidden (even while the hide is still animating) starts collapsed again.
    static func expands(_ current: Bool, for content: HUDContent, after previous: HUDContent? = nil) -> Bool {
        let grown: Bool
        if case .hidden? = previous { grown = false } else { grown = current }
        switch content {
        case .hidden: return false
        case .listening(_, _, let preview, _, _, _): return grown || !preview.isEmpty
        default: return grown
        }
    }

    private static func kind(_ content: HUDContent) -> Int {
        switch content {
        case .hidden: 0
        case .listening: 1
        case .working: 2
        case .message: 3
        case .error: 4
        }
    }

    /// The built-in notch width, so capsules on other screens match it.
    private static var referenceWidth: CGFloat {
        NSScreen.screens.lazy.compactMap { NotchLayout.notchWidth(layoutScreen($0)) }.first
            ?? NotchLayout.fallbackWidth
    }

    private static func layoutScreen(_ screen: NSScreen) -> NotchLayout.Screen {
        NotchLayout.Screen(frame: screen.frame, visibleFrame: screen.visibleFrame, safeTop: screen.safeAreaInsets.top,
                           auxLeft: screen.auxiliaryTopLeftArea, auxRight: screen.auxiliaryTopRightArea)
    }

    private func activeScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }
}

extension HUDPanelController: DictationPresenter {}
