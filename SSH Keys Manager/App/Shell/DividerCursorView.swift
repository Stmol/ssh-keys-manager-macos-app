import AppKit
import SwiftUI

/// Transparent, cursor-only overlay pinned to the split divider — the
/// second, tracking-area-based resize-cursor channel.
///
/// On this OS the native divider's resize cursor comes through AppKit's
/// per-window cursor-rect channel, which SwiftUI-hosted windows only
/// rebuild on a mouseDown, a key-window change, or an explicit
/// invalidateCursorRects (the known macOS 15+ case: the hosting view
/// manages the pointer itself, so content that attaches later has a dead
/// AppKit-rect cursor until the first click — SO 79774260, ghostty #3257,
/// nsh #1512). The collapse guard covers that gap with its reassert timer
/// and invalidateCursorRects calls; this overlay adds a channel that is
/// immune to the rect race entirely — mouseEntered sets the cursor
/// through AppKit tracking, no cursor rects involved.
///
/// The overlay is event-transparent — hitTest returns nil, so divider
/// dragging, hover tracking, and accessibility are untouched.
///
/// `viewDidMoveToWindow` is the guard's observed attach event (phase 6
/// backlog, replacing the attachment-signature polling compare): split
/// trees of inactive tabs detach and re-attach without firing any
/// notification the guard observes, but the overlay rides inside the
/// tree, so its own window attach is the moment the native divider's
/// cursor rects must be re-registered — the window's AppKit cursor rects
/// are otherwise click-armed only.
final class DividerCursorView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        // .inVisibleRect keeps the area covering the view as its frame is
        // moved to follow the divider.
        addTrackingArea(
            NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
        )
    }

    required init?(coder: NSCoder) {
        fatalError("DividerCursorView is created in code only")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        // The split tree (re)attached to a window: force-register the
        // native divider's cursor rect now, instead of waiting for the
        // next click or key-window change. This is also the pre-layout
        // cross-tab width sync moment (PR #17 review round 3): the attach
        // happens before the tree's first layout in the window, so the
        // shared width written here is the one that first renders — the
        // stale per-tab width never gets a frame.
        guard window != nil, let splitView = superview else {
            return
        }

        if let splitView = splitView as? NSSplitView {
            SidebarCollapseGuard.treeDidAttach(splitView)
        }

        for subview in splitView.subviews {
            splitView.window?.invalidateCursorRects(for: subview)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        NSCursor.resizeLeftRight.set()
    }

    override func mouseExited(with event: NSEvent) {
        // Only downgrade our own cursor: a text field under the pointer may
        // already have set its I-beam during the same transition.
        if NSCursor.current === NSCursor.resizeLeftRight {
            NSCursor.arrow.set()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // The tracking area can (re)register while the mouse already sits
        // inside the band; no mouseEntered fires for it, so re-assert the
        // resize cursor (the nsh remember-and-re-assert pattern).
        if window?.isKeyWindow == true,
           NSCursor.current !== NSCursor.resizeLeftRight,
           mouseInside() {
            NSCursor.resizeLeftRight.set()
        }
    }

    private func mouseInside() -> Bool {
        guard let window else {
            return false
        }
        let inWindow = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        return NSPointInRect(inWindow, visibleRect)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}
