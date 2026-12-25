import AppKit
import GestureEngine

/// A window that floats above the menu bar and never takes focus.
public final class IslandPanel: NSPanel {
    init(contentRect: CGRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        // Just above the menu bar, and below menus and system alerts.
        // Must follow `isFloatingPanel`, which resets the level.
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        isExcludedFromWindowsMenu = true
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    /// AppKit would otherwise push the window down below the menu bar.
    public override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Receives the pointer for the whole island.
final class IslandContainerView: NSView {
    /// The pointer entered or left.
    var onPointerChange: (() -> Void)?
    var onClick: (() -> Void)?
    var onMiddleClick: (() -> Void)?
    var onScroll: ((ScrollSample) -> Void)?
    /// When true, clicks go to the controls inside the island.
    var passesClicksToContent = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return passesClicksToContent || hit == nil ? hit : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { onPointerChange?() }
    override func mouseExited(with event: NSEvent) { onPointerChange?() }

    /// Opens on the press, not on the release, which comes a tenth of a second later.
    override func mouseDown(with event: NSEvent) { onClick?() }

    override func otherMouseUp(with event: NSEvent) {
        if event.buttonNumber == 2 { onMiddleClick?() }
    }

    override func scrollWheel(with event: NSEvent) {
        onScroll?(ScrollSample(event))
    }
}

extension ScrollSample {
    init(_ event: NSEvent) {
        let phase: Phase = switch event.phase {
        case .began: .began
        case .changed: .changed
        case .ended: .ended
        case .cancelled: .cancelled
        default: .none
        }
        // With natural scrolling, deltas already follow the fingers.
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        self.init(
            phase: phase,
            isMomentum: !event.momentumPhase.isEmpty,
            dx: event.scrollingDeltaX * sign,
            dy: event.scrollingDeltaY * sign,
            time: event.timestamp
        )
    }
}
