import AppKit
import SwiftTerm

/// Hosts the cached terminal views and gives the text the SAME margin on the
/// left and the right.
///
/// SwiftTerm fills its frame from the left with `floor(width / cellWidth)`
/// columns, so whatever does not divide evenly — up to a whole cell — piles up
/// on the right, and its scroller reserves a strip there too. Pinning the view
/// to the host's edges (as before, with a 6 pt leading pad) left text nearly
/// touching the left edge and a ragged gap on the right. Here each terminal is
/// sized to a whole number of columns and centred, with its scroller inside
/// the right margin.
final class TerminalHostView: NSView {
    /// The smallest gap between the window's content edge and the text.
    static let minimumMargin: CGFloat = 12

    /// Held by `runWhenSized` until the first layout that has a size.
    private var whenSized: (() -> Void)?

    private var hasSize: Bool { bounds.width > 0 && bounds.height > 0 }

    override func layout() {
        super.layout()
        frameTerminals()
        if hasSize, let action = whenSized {
            whenSized = nil
            action()
        }
    }

    /// Runs `action` once the host has a size and every terminal in it is
    /// framed to that size — now if it already has one, else on the first
    /// layout that does. A later call replaces an action still waiting.
    ///
    /// This is the gate for handing a terminal its buffered replay. SwiftUI
    /// calls the first `updateNSView` of a new host (the first session, and
    /// every cross-server switch) before it sizes it, and a terminal view made
    /// there is SwiftTerm's default 80×25. A replay fed then puts a redraw the
    /// program drew for the real width into 80 columns — every word past column
    /// 80 clamped to the last column, one per line — and nothing repaints it:
    /// the size the view reports afterwards equals the PTY's, so no SIGWINCH.
    func runWhenSized(_ action: @escaping () -> Void) {
        guard hasSize else {
            whenSized = action
            needsLayout = true
            return
        }
        whenSized = nil
        frameTerminals()
        action()
    }

    private func frameTerminals() {
        for case let terminal as TerminalView in subviews {
            let scale = window?.backingScaleFactor ?? 2
            let cell = Self.cellWidth(font: terminal.font, scale: scale)
            let reserved = Self.reservedWidth(of: terminal, cellWidth: cell)
            terminal.frame = Self.terminalFrame(in: bounds, cellWidth: cell, reservedWidth: reserved,
                                                minimumMargin: Self.minimumMargin, scale: scale)
        }
    }

    /// The terminal's frame: whole columns, centred, so the text has equal
    /// margins left and right (each at least `minimumMargin`); `reservedWidth`
    /// (SwiftTerm's scroller strip) extends the frame into the right margin
    /// and is never counted as text. The offset snaps to the pixel grid
    /// (`scale`), so the two margins differ by at most one pixel.
    static func terminalFrame(in bounds: CGRect, cellWidth: CGFloat, reservedWidth: CGFloat,
                              minimumMargin: CGFloat, scale: CGFloat = 2) -> CGRect {
        guard cellWidth > 0, bounds.width > 0 else { return bounds }
        let margin = max(minimumMargin, reservedWidth)
        let columns = max(1, floor((bounds.width - 2 * margin) / cellWidth))
        let textWidth = columns * cellWidth
        let x = (((bounds.width - textWidth) / 2) * scale).rounded(.down) / scale
        return CGRect(x: bounds.minX + x, y: bounds.minY,
                      width: textWidth + reservedWidth, height: bounds.height)
    }

    /// SwiftTerm's own cell width (`computeFontDimensions` on macOS): the "W"
    /// advance, snapped up to the pixel grid.
    static func cellWidth(font: NSFont, scale: CGFloat) -> CGFloat {
        let glyph = font.glyph(withName: "W")
        let advance = font.advancement(forGlyph: glyph).width
        return max(1, ceil(advance * scale) / scale)
    }

    /// The width SwiftTerm keeps for its scroller, read from its public
    /// optimal-frame size (columns × cell + that strip).
    private static func reservedWidth(of terminal: TerminalView, cellWidth: CGFloat) -> CGFloat {
        let cols = CGFloat(terminal.getTerminal().cols)
        return max(0, terminal.getOptimalFrameSize().width - cols * cellWidth)
    }
}
