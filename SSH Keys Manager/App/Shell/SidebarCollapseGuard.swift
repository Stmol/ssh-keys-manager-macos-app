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

/// Blocks the sidebar item's AppKit collapse path (owner decision 2026-12-09,
/// round 6: the sidebar is a permanent content column, not a navigation
/// sidebar). The SwiftUI layer removes the toolbar toggle and the shortcut
/// router swallows the system sidebar shortcut; this guard closes the last
/// remaining path — dragging the divider past the minimum width, which
/// NSSplitViewController treats as a collapse request. Without it the column
/// could be collapsed with no way back, because the restore toggle is gone
/// by design. Re-asserted on split-view resizes and window focus, since the
/// SwiftUI bridge may reconfigure its items when tabs switch or content
/// re-renders.
final class SidebarCollapseGuard {
    private static var observers: [NSObjectProtocol] = []
    private static var isApplying = false
    private static var reassertTimer: Timer?
    private static var observedWidths: [ObjectIdentifier: CGFloat] = [:]
    /// End of the launch-window heal (see `apply`): a few seconds after
    /// install, or as soon as any attached tree lands at or above the
    /// wide-toolbar threshold.
    private static var startupHealDeadline = Date.distantFuture
    /// The sidebar width SHARED by both areas (owner decision, PR #17
    /// remark 5): the model's `sidebarWidth`, read through the app
    /// delegate's provider. Attached split trees that diverge from it
    /// (a tab re-attaching at its stale width) are healed back.
    private static var sharedSidebarWidthProvider: (() -> CGFloat)?

    static func install(sharedSidebarWidthProvider: (() -> CGFloat)? = nil) {
        guard observers.isEmpty else {
            return
        }

        Self.sharedSidebarWidthProvider = sharedSidebarWidthProvider
        startupHealDeadline = Date().addingTimeInterval(3)

        reassertTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            apply(settledOnly: true)
        }
        if let reassertTimer {
            RunLoop.main.add(reassertTimer, forMode: .common)
        }
        apply()
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSSplitView.didResizeSubviewsNotification,
            object: nil,
            queue: .main
        ) { _ in
            // Notification passes fire during EVERY drag step — mouse,
            // keyboard, and AX alike. The width sync must NOT run here
            // (owner round 8 F4): a keyboard/AX divider drag holds no
            // mouse button, so the notification pass's only no-fight
            // guard (pressedMouseButtons) never fires, and the sync would
            // read the model's pre-GeometryReader width and yank the
            // divider back on every step — Full Keyboard Access arrows
            // could not move the divider at all. The notification pass
            // still runs apply() for the launch heal and the item
            // property reasserts; the cross-tab width sync runs only in
            // the settled timer pass and the pre-layout attach heal.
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

    /// The sidebars are content columns (Mail message-list pattern), never
    /// navigation sidebars, so they must not be collapsible. SwiftUI's
    /// NavigationSplitView exposes no API to forbid collapsing, so this walks
    /// the bridged NSSplitViews and turns off collapse on their AppKit
    /// items. Reasserted on resize and window activation in case the bridge
    /// recreates items; guarded against reentry because uncollapsing an
    /// item posts resize notifications synchronously.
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

                // Timer passes touch only trees whose sidebar width has
                // stopped moving: newly attached trees (inactive-tab splits)
                // first report a pre-layout width, and writing item
                // properties in that window races the bridge's own layout
                // and pins the column at the wrong width (measured round 9:
                // Config restored at 200 instead of 320). Notification
                // passes fire after a resize completes, so they are always
                // safe and refresh the observed width.
                let splitID = ObjectIdentifier(splitView)
                let currentWidth = splitView.arrangedSubviews.first?.frame.width ?? 0
                if settledOnly, observedWidths[splitID] != currentWidth {
                    seenWidths[splitID] = currentWidth
                    continue
                }
                seenWidths[splitID] = currentWidth

                // Startup width heal (phase 6 round 3): the SwiftUI bridge
                // first lays the sidebar out offscreen at its own default
                // (measured: 144pt) with the item's minimumThickness still
                // at the bridge default 140 — the declared
                // navigationSplitViewColumnWidth(min:ideal:max:) values do
                // NOT reach the AppKit item, and the minimumThickness write
                // below only constrains FUTURE resizes, never re-lays the
                // column out. The column therefore stays pinned at 144 (or
                // clamps to 200) forever, the sidebar reads as narrow, and
                // the toolbar opens in the "..." pull-down mode — the owner
                // requirement is the opposite: at EVERY app start the full
                // toolbar must be visible, so the column must land at or
                // above the 280pt wide-toolbar threshold.
                //
                // Two tiers, both moving the divider to the ideal width.
                // Below the 200pt minimum is never a legal user state
                // (drags cannot go below it), so it is always this
                // pre-constraint pin or a stale saved split frame from a
                // pre-fix launch, healed on every pass. A width in
                // [200, 280) IS a legal user state mid-session (the user
                // may narrow the column), so it is healed only during the
                // launch window — the first seconds after install — and
                // the window closes as soon as any attached tree lands at
                // or above the threshold, so mid-session drags are never
                // fought.
                if splitView.window != nil, currentWidth > 0 {
                    if currentWidth >= AppModel.sidebarToolbarWideMinimumWidth {
                        startupHealDeadline = .distantPast
                    } else if currentWidth < AppModel.sidebarMinColumnWidth
                        || Date() < startupHealDeadline {
                        splitView.setPosition(
                            AppModel.sidebarIdealColumnWidth,
                            ofDividerAt: 0
                        )
                    }

                    // Settled pass only (owner round 8 F4): the timer's
                    // settledOnly pass syncs splits whose observed width
                    // has stopped moving, and notification passes never
                    // sync. Mouse drags are never fought (the button is
                    // held throughout, and the GeometryReader feeds the
                    // model before any settled tick). Keyboard/AX drags
                    // are unopposed by the notification path by
                    // construction, but the settle detection has a
                    // narrow residual: notification passes refresh
                    // observedWidths too, so one keyboard-drag step can
                    // mark the tree settled before the GeometryReader's
                    // onChange lands, and a 0.25s tick inside that
                    // window can still yank a single step (round 9 G4 —
                    // feeding observedWidths only from settled passes is
                    // the backlog hardening). The pre-layout attach heal
                    // covers the tab-switch case before first render.
                    if settledOnly {
                        syncToSharedWidth(splitView, currentWidth: currentWidth)
                    }
                }

                for item in controller.splitViewItems where item.behavior == .sidebar {
                    // Write only when a value differs. The reassert timer
                    // calls this pass four times a second and
                    // notifications fire during divider drags;
                    // unconditional NSSplitViewItem property writes
                    // re-run AppKit layout on the main thread at every
                    // tick (owner remark, round 7), so a steady-state
                    // pass must be read-only.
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
                // Keep a cursor-only overlay pinned to the divider (see
                // DividerCursorView); its frame follows every divider move.
                // The bridge reports dividerThickness as 1 and the divider
                // line itself is half a point (measured via the AX splitter),
                // so the band is centered on the sidebar column edge with
                // the standard ~10pt AppKit divider hit width. Overlay
                // creation invalidates the window's cursor rects once; the
                // overlay's own viewDidMoveToWindow covers every later
                // (re)attach of the split tree — the observed attach event
                // that replaces the former attachment-signature compare.
                let sidebarMaxX = splitView.arrangedSubviews.first?.frame.maxX ?? 0
                let dividerFrame = CGRect(
                    x: sidebarMaxX - 5,
                    y: 0,
                    width: 10,
                    height: splitView.bounds.height
                )
                if let overlay = splitView.subviews.compactMap({ $0 as? DividerCursorView }).first {
                    if overlay.frame != dividerFrame {
                        overlay.frame = dividerFrame
                    }
                } else {
                    splitView.addSubview(DividerCursorView(frame: dividerFrame))
                    for subview in splitView.subviews {
                        splitView.window?.invalidateCursorRects(for: subview)
                    }
                }
            }
        }

        // Drop entries whose split tree went away; keep the rest.
        observedWidths = seenWidths
    }

    /// Pure width-sync decision, shared by the pre-layout attach heal and
    /// the settled sync pass so the semantics are frozen in unit tests: a
    /// tree needs the shared width written when its width measurably
    /// differs and no (left) mouse button is held — a live divider drag
    /// is never fought.
    static func needsSync(
        currentWidth: CGFloat,
        sharedWidth: CGFloat,
        tolerance: CGFloat = 0.5,
        isLeftMouseButtonDown: Bool
    ) -> Bool {
        !isLeftMouseButtonDown && abs(currentWidth - sharedWidth) > tolerance
    }

    /// Pre-layout cross-tab sync (owner decision, PR #17 review round 3).
    /// The round-2 sync was a post-settle heal: the re-attaching tab's
    /// tree first laid out at its own stale NSSplitViewItem thickness,
    /// rendered that width, and only then snapped to the shared width —
    /// the owner saw the jump. `viewDidMoveToWindow` (via the divider
    /// overlay, which rides inside the tree) fires while the tree is
    /// re-attaching, BEFORE its first layout in the window, so writing
    /// the shared width here means the stale width never renders. The
    /// settled-pass sync stays as the backup for paths that slip past
    /// this moment (e.g. a tab switch made while the mouse is still
    /// down). Same OSS-established shape as the settled sync: one
    /// coordinator owns both splits and writes the width of the split
    /// that is NOT being interacted with.
    static func treeDidAttach(_ splitView: NSSplitView) {
        guard splitView.window != nil,
              let sharedWidth = sharedSidebarWidthProvider?() else {
            return
        }

        let currentWidth = splitView.arrangedSubviews.first?.frame.width ?? 0
        guard needsSync(
            currentWidth: currentWidth,
            sharedWidth: sharedWidth,
            isLeftMouseButtonDown: NSEvent.pressedMouseButtons & 1 != 0
        ) else {
            return
        }

        splitView.setPosition(sharedWidth, ofDividerAt: 0)
    }

    /// Cross-tab width synchronization (owner decision, PR #17 remark 5):
    /// both areas' sidebar columns are ONE column of the shared model
    /// width. Each tab hosts its own bridged `NSSplitView`, and the inactive
    /// tab's tree detaches — so after a tab switch the newly attached tree
    /// lays out at its own stale width. This heals it back to the shared
    /// width. Called ONLY from the settled timer pass (never the
    /// notification pass — owner round 8 F4, keyboard/AX drags hold no
    /// mouse button, so a mid-drag notification sync would fight them);
    /// the pre-layout attach heal covers the switch itself. Two protections
    /// against fighting the user:
    /// – Mouse drags are never fought: the held button keeps the gate
    ///   below closed, and the GeometryReader feeds the model before any
    ///   settled tick can disagree. Keyboard/AX drags are unopposed by
    ///   the notification path by construction, with one narrow
    ///   residual: a settled tick landing between a drag step and the
    ///   GeometryReader's onChange can yank a single step (round 9 G4 —
    ///   the backlog hardening feeds the settle detection only from
    ///   settled passes). The mouse-button gate additionally skips the
    ///   mouse-held tab-switch escape, which lands after the attach
    ///   heal refused to run.
    /// – Below-minimum and launch-window heals (above) run first, so a
    ///   pre-constraint pin still lands at the ideal width.
    private static func syncToSharedWidth(_ splitView: NSSplitView, currentWidth: CGFloat) {
        guard let sharedWidth = sharedSidebarWidthProvider?(),
              needsSync(
                currentWidth: currentWidth,
                sharedWidth: sharedWidth,
                isLeftMouseButtonDown: NSEvent.pressedMouseButtons & 1 != 0
              ) else {
            return
        }

        splitView.setPosition(sharedWidth, ofDividerAt: 0)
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
