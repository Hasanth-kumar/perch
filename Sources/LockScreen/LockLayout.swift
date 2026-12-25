import CoreGraphics

/// Finds room between the clock and the login controls. Pure.
///
/// macOS does not say where those are, so generous parts of the screen are ruled out.
/// If the widgets do not fit in what is left, they are not shown.
public struct LockLayout: Equatable, Sendable {
    /// From the top: the date and the clock.
    public static let clockShare: CGFloat = 0.28
    /// From the bottom: the name, picture, password field, hints and power buttons.
    public static let loginShare: CGFloat = 0.36

    public static let rowSize = CGSize(width: 520, height: 38)
    public static let gap: CGFloat = 14
    static let margin: CGFloat = 20

    public var row: CGRect?
    public var player: CGRect?

    public static func allowedArea(in screen: CGRect) -> CGRect {
        CGRect(
            x: screen.minX + margin, y: screen.minY + screen.height * loginShare,
            width: max(screen.width - margin * 2, 0), height: max(screen.height * (1 - loginShare - clockShare), 0)
        )
    }

    /// The player has priority, because the row only repeats what can be seen elsewhere.
    public init(screen: CGRect, hasRow: Bool, playerSize: CGSize?) {
        let area = Self.allowedArea(in: screen)
        func place(_ size: CGSize, top: CGFloat) -> CGRect? {
            let frame = CGRect(x: (screen.midX - size.width / 2).rounded(), y: (top - size.height).rounded(), width: size.width, height: size.height)
            // Checked last, on the final numbers, whatever happened above.
            return area.insetBy(dx: -0.5, dy: -0.5).contains(frame) && frame.width > 0 && frame.height > 0 ? frame : nil
        }
        guard let playerSize else {
            row = hasRow ? place(Self.rowSize, top: area.maxY) : nil
            player = nil
            return
        }
        if hasRow, let row = place(Self.rowSize, top: area.maxY), let player = place(playerSize, top: row.minY - Self.gap) {
            self.row = row
            self.player = player
        } else {
            row = nil
            player = place(playerSize, top: area.maxY)
        }
    }
}
