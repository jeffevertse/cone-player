import AppKit
import Observation

/// Hides the top bar, control bar and pointer while a video plays and the pointer rests,
/// as in the Figma's "Player – hide UI". Moving the pointer brings them back.
@MainActor
@Observable
final class ControlsVisibility {
    private(set) var isHidden = false

    /// Whether hiding is allowed right now: a video playing, the setting on, no popover open.
    @ObservationIgnored var canHide: () -> Bool = { false }
    @ObservationIgnored var delay: () -> Duration = { .seconds(3) }
    /// The controls stay while the pointer is on either bar.
    @ObservationIgnored private var barsUnderPointer: Set<String> = []
    @ObservationIgnored private var hideTask: Task<Void, Never>?
    @ObservationIgnored private var monitor: Any?

    /// Watches the pointer and clicks anywhere in the app's windows. SwiftUI's hover
    /// tracking doesn't see the pointer over VLC's video view, so this works at the
    /// event level instead.
    func startWatchingPointer() {
        // Again on each call, for a window reopened after being closed.
        NSApp.windows.forEach { $0.acceptsMouseMovedEvents = true }
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel, .leftMouseDragged]
        ) { [weak self] event in
            MainActor.assumeIsolated { self?.activity() }
            return event
        }
    }

    /// The pointer moved or playback changed: show the controls and start counting again.
    func activity() {
        show()
        scheduleHide()
    }

    /// "Hide Controls" in the player's menu: hide now, until the pointer moves.
    func hideNow() {
        hideTask?.cancel()
        if canHide() { setHidden(true) }
    }

    func pointer(isOver bar: String, _ isOver: Bool) {
        if isOver { barsUnderPointer.insert(bar) } else { barsUnderPointer.remove(bar) }
        activity()
    }

    private func show() {
        hideTask?.cancel()
        setHidden(false)
    }

    private func scheduleHide() {
        hideTask?.cancel()
        guard canHide(), barsUnderPointer.isEmpty else { return }
        let delay = delay()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, self.canHide(), self.barsUnderPointer.isEmpty else { return }
            self.setHidden(true)
        }
    }

    private func setHidden(_ hidden: Bool) {
        guard hidden != isHidden else { return }
        isHidden = hidden
        if hidden { NSCursor.setHiddenUntilMouseMoves(true) }
    }

    /// A popover (the queue) or sheet is showing, which the controls shouldn't hide under.
    static var isShowingPopoverOrSheet: Bool {
        NSApp.windows.contains { window in
            window.isVisible && (window.sheetParent != nil || String(describing: type(of: window)).contains("Popover"))
        }
    }

    static var isFullScreen: Bool {
        NSApp.mainWindow?.styleMask.contains(.fullScreen) ?? false
    }
}
