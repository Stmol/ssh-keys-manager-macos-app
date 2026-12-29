import AppKit

/// The sidebar stays visible when the divider reaches its minimum width.
/// SwiftUI hides the toggle, but AppKit also supports collapsing by drag.
final class SidebarCollapseGuard {
    private static var observers: [NSObjectProtocol] = []
    private static var isApplying = false
    private static var observedWidths: [ObjectIdentifier: CGFloat] = [:]
    private static var startupHeal = StartupHeal(deadline: .distantPast)
    /// Used only when the shared split view attaches to a window.
    private static var sharedSidebarWidthProvider: (() -> CGFloat)?

    static func install(sharedSidebarWidthProvider: (() -> CGFloat)? = nil) {
        guard observers.isEmpty else {
            return
        }

        Self.sharedSidebarWidthProvider = sharedSidebarWidthProvider
        startupHeal = StartupHeal(deadline: Date().addingTimeInterval(3))

        // The bridge may finish installing its split after the first key-window
        // notification. Retry during launch only. Switching detail tabs keeps
        // the same split, so resize and focus notifications suffice afterwards.
        apply()
        if startupHeal.isActive {
            let timer = Timer(timeInterval: 0.25, repeats: true) { timer in
                MainActor.assumeIsolated {
                    apply(settledOnly: true)
                    if !startupHeal.isActive {
                        timer.invalidate()
                        observedWidths.removeAll()
                    }
                }
            }
            RunLoop.main.add(timer, forMode: .common)
        }

        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSSplitView.didResizeSubviewsNotification,
            object: nil,
            queue: .main
        ) { _ in
            // The model can lag a mouse, keyboard or accessibility resize.
            // Never restore its width in response to a resize notification.
            apply()
        })
        observers.append(center.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { _ in
            apply()
        })
    }

    /// Changing a split item can post resize notifications synchronously.
    static func apply(settledOnly: Bool = false) {
        guard !isApplying else {
            return
        }
        isApplying = true
        defer {
            isApplying = false
        }

        var seenWidths: [ObjectIdentifier: CGFloat] = [:]
        for window in NSApp.windows {
            guard let contentView = window.contentView else {
                continue
            }

            for splitView in Self.splitViews(in: contentView) {
                guard let controller = splitView.delegate as? NSSplitViewController else {
                    continue
                }

                let currentWidth = splitView.arrangedSubviews.first?.frame.width ?? 0
                // Avoid constraining a provisional width during launch layout.
                if settledOnly {
                    let splitID = ObjectIdentifier(splitView)
                    seenWidths[splitID] = currentWidth
                    if observedWidths[splitID] != currentWidth {
                        continue
                    }
                }

                // The bridge can initially lay out below the requested minimum.
                // Setting minimumThickness only constrains future resizes. Open
                // wide enough for all actions, then allow legal narrow widths.
                if let window = splitView.window, startupHeal.shouldRestore(
                    currentWidth: currentWidth,
                    isLeftMouseButtonDown: NSEvent.pressedMouseButtons & 1 != 0,
                    isHandlingDrag: isHandlingDrag(in: window)
                ) {
                    setSidebarWidth(AppModel.sidebarIdealColumnWidth, in: splitView)
                }

                for item in controller.splitViewItems where item.behavior == .sidebar {
                    // Avoid triggering another layout on every drag step.
                    if item.isCollapsed {
                        item.isCollapsed = false
                    }
                    if item.canCollapse {
                        item.canCollapse = false
                    }
                    if item.minimumThickness != AppModel.sidebarMinColumnWidth {
                        item.minimumThickness = AppModel.sidebarMinColumnWidth
                    }
                    if item.maximumThickness != AppModel.sidebarMaxColumnWidth {
                        item.maximumThickness = AppModel.sidebarMaxColumnWidth
                    }
                }
                let overlay: DividerCursorView
                if let existing = splitView.subviews.compactMap({ $0 as? DividerCursorView }).first {
                    overlay = existing
                } else {
                    overlay = DividerCursorView(frame: .zero)
                    splitView.addSubview(overlay)
                }

                // Attaching the overlay can synchronously restore the sidebar
                // width, so measure the divider after addSubview returns.
                // The 10pt band only limits hover tracking. AppKit hit
                // testing determines the actual draggable region.
                let sidebarMaxX = splitView.arrangedSubviews.first?.frame.maxX ?? 0
                let dividerFrame = CGRect(
                    x: sidebarMaxX - 5,
                    y: 0,
                    width: 10,
                    height: splitView.bounds.height
                )
                if overlay.frame != dividerFrame {
                    overlay.frame = dividerFrame
                }
            }
        }

        if settledOnly {
            observedWidths = seenWidths
        }
    }

    /// Avoid rounding-only changes and never interrupt a mouse drag.
    static func needsSync(
        currentWidth: CGFloat,
        sharedWidth: CGFloat,
        tolerance: CGFloat = 0.5,
        isLeftMouseButtonDown: Bool
    ) -> Bool {
        !isLeftMouseButtonDown && abs(currentWidth - sharedWidth) > tolerance
    }

    /// Restore the width on attachment before the split's first layout.
    /// Both tabs use the same split throughout normal interaction.
    static func treeDidAttach(_ splitView: NSSplitView) {
        guard let window = splitView.window,
              let sharedWidth = sharedSidebarWidthProvider?() else {
            return
        }

        let currentWidth = splitView.arrangedSubviews.first?.frame.width ?? 0
        let dragging = isHandlingDrag(in: window)
        startupHeal.observeWidth(currentWidth, isHandlingDrag: dragging)
        guard needsSync(
            currentWidth: currentWidth,
            sharedWidth: sharedWidth,
            isLeftMouseButtonDown: dragging || NSEvent.pressedMouseButtons & 1 != 0
        ) else {
            return
        }

        setSidebarWidth(sharedWidth, in: splitView)
    }

    // The physical button can already be up when AppKit delivers a queued drag.
    private static func isHandlingDrag(in window: NSWindow) -> Bool {
        guard let event = NSApp.currentEvent, event.type == .leftMouseDragged else { return false }
        return event.window === window
    }

    private static func setSidebarWidth(_ width: CGFloat, in splitView: NSSplitView) {
        splitView.setPosition(width, ofDividerAt: 0)
        // Synchronous resize notifications can be suppressed by isApplying.
        // Check the actual result even when no later notification arrives.
        startupHeal.observeWidth(splitView.arrangedSubviews.first?.frame.width ?? 0)
    }

    struct StartupHeal {
        var deadline: Date
        var isActive: Bool { Date() < deadline }

        mutating func observeWidth(_ width: CGFloat, isHandlingDrag: Bool = false) {
            // A legal drag must also survive the first pass after mouse-up.
            if AppModel.isSidebarToolbarWide(width)
                || (isHandlingDrag && width >= AppModel.sidebarMinColumnWidth) {
                deadline = .distantPast
            }
        }

        mutating func shouldRestore(
            currentWidth: CGFloat,
            isLeftMouseButtonDown: Bool,
            isHandlingDrag: Bool = false
        ) -> Bool {
            observeWidth(currentWidth, isHandlingDrag: isHandlingDrag)
            guard currentWidth > 0, !isLeftMouseButtonDown, !isHandlingDrag else { return false }
            return currentWidth < AppModel.sidebarMinColumnWidth || isActive
        }
    }

    private static func splitViews(in view: NSView) -> [NSSplitView] {
        var out: [NSSplitView] = []
        if let split = view as? NSSplitView {
            out.append(split)
        }

        for subview in view.subviews {
            out.append(contentsOf: splitViews(in: subview))
        }

        return out
    }
}
