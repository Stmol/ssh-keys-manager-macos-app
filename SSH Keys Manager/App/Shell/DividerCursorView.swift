import AppKit

/// SwiftUI-hosted windows may leave the native divider's cursor rects
/// inactive until the first click. Track hover independently while keeping
/// all clicks and drags with AppKit.
final class DividerCursorView: NSView {
    private var showingResizeCursor = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        // .inVisibleRect keeps the area covering the view as its frame is
        // moved to follow the divider.
        addTrackingArea(
            NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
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

        // Restore the width and register native cursor rects on attachment,
        // including when the window is reopened.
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
        updateCursor(at: event.locationInWindow)
    }

    override func mouseMoved(with event: NSEvent) {
        updateCursor(at: event.locationInWindow)
    }

    override func cursorUpdate(with event: NSEvent) {
        updateCursor(at: event.locationInWindow)
    }

    override func mouseExited(with event: NSEvent) {
        clearResizeCursor()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // The divider can move under a stationary pointer without an enter event.
        if let window, window.isKeyWindow, NSEvent.pressedMouseButtons == 0 {
            updateCursor(at: window.mouseLocationOutsideOfEventStream)
        }
    }

    private func updateCursor(at point: NSPoint) {
        // The native drag target can start and end inside the tracking band.
        // hitTest expects coordinates in the receiver's superview.
        guard visibleRect.contains(convert(point, from: nil)),
              let splitView = superview as? NSSplitView,
              let content = window?.contentView,
              let parent = content.superview,
              content.hitTest(parent.convert(point, from: nil)) === splitView else {
            clearResizeCursor()
            return
        }

        showingResizeCursor = true
        NSCursor.columnResize.set()
    }

    private func clearResizeCursor() {
        // Leave any cursor already supplied by the neighboring pane intact.
        if showingResizeCursor, NSCursor.current === NSCursor.columnResize {
            NSCursor.arrow.set()
        }
        showingResizeCursor = false
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}
