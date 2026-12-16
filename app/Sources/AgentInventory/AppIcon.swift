import AppKit
import SwiftUI

/// Two agents, a terminal and the inventory that keeps track of them: a clipboard with a face and a tick for a
/// mouth. The menu bar shows only the clipboard.
///
/// Drawn in code so the menu bar, the panel and the bundle icon share one source.
/// `scripts/build-app.sh` compiles this file with `scripts/make-icon.swift` to write `AppIcon.icns`.
enum AppIcon {
    /// Single-colour version for the menu bar. macOS tints it to match the bar.
    static let menuBar: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            drawGlyph(in: context)
            return true
        }
        image.isTemplate = true
        // For VoiceOver: MenuBarExtra does not pass `accessibilityLabel` on to the menu bar button.
        image.accessibilityDescription = "Agent Inventory"
        return image
    }()

    /// Full-colour version for the panel header.
    static let tile = NSImage(size: NSSize(width: 100, height: 100), flipped: true) { _ in
        guard let context = NSGraphicsContext.current?.cgContext else { return false }
        drawTile(in: context)
        return true
    }

    /// Draws the colour icon on a 100 × 100 grid with the origin at the top left.
    static func drawTile(in context: CGContext) {
        let tile = CGPath(roundedRect: CGRect(x: 0.5, y: 0.5, width: 99, height: 99),
                          cornerWidth: 22.5, cornerHeight: 22.5, transform: nil)
        context.addPath(tile)
        context.setFillColor(color(Theme.card))
        context.setStrokeColor(color(Theme.line))
        context.setLineWidth(1)
        context.drawPath(using: .fillStroke)

        // The colours the panel gives to Claude Code and Codex, then the app's own. The agents look at the centre.
        fillSlot(at: CGPoint(x: 17, y: 17), HostTile.style(for: "Claude Code").fill, in: context)
        fillSlot(at: CGPoint(x: 52, y: 17), HostTile.style(for: "Codex").fill, in: context)
        fillSlot(at: CGPoint(x: 17, y: 52), Theme.accent, in: context)
        context.setFillColor(color(Theme.card))
        fillCircles([CGPoint(x: 28.5, y: 34), CGPoint(x: 39.5, y: 34)], radius: 3.8, in: context)
        fillCircles([CGPoint(x: 28.5, y: 66), CGPoint(x: 39.5, y: 66)], radius: 3.8, in: context)

        // The terminal prompt: >_
        context.setStrokeColor(color(Theme.card))
        context.setLineWidth(3.8)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.addLines(between: [CGPoint(x: 60, y: 26.5), CGPoint(x: 66.5, y: 32.5), CGPoint(x: 60, y: 38.5)])
        context.addLines(between: [CGPoint(x: 69.5, y: 38.5), CGPoint(x: 75.5, y: 38.5)])
        context.strokePath()

        // The inventory. The clip is outlined in the tile colour to stand out from the board.
        context.setFillColor(color(HostTile.style(for: "OpenCode").fill))
        fillRounded(CGRect(x: 52, y: 55, width: 31, height: 28), radius: 8, in: context)
        context.setFillColor(color(Theme.card))
        fillRounded(CGRect(x: 57.5, y: 50, width: 20, height: 11), radius: 5, in: context)
        context.setFillColor(color(Theme.accent))
        fillRounded(CGRect(x: 59.5, y: 52, width: 16, height: 7), radius: 3, in: context)
        context.setFillColor(color(Theme.text))
        fillCircles([CGPoint(x: 61, y: 66), CGPoint(x: 74, y: 66)], radius: 3.2, in: context)
        context.setStrokeColor(color(Theme.text))
        context.setLineWidth(3.2)
        context.addLines(between: [CGPoint(x: 63, y: 74.5), CGPoint(x: 66.5, y: 78), CGPoint(x: 72, y: 73.2)])
        context.strokePath()
    }

    /// Draws the menu bar glyph on an 18 × 18 grid with the origin at the top left. Its edges sit on whole
    /// points to stay sharp on displays that are not Retina.
    private static func drawGlyph(in context: CGContext) {
        // The face is cut out, so the bar shows through it.
        let face = CGMutablePath()
        face.addRoundedRect(in: CGRect(x: 5, y: 6, width: 2, height: 3), cornerWidth: 0.6, cornerHeight: 0.6)
        face.addRoundedRect(in: CGRect(x: 11, y: 6, width: 2, height: 3), cornerWidth: 0.6, cornerHeight: 0.6)
        let tick = CGMutablePath()
        tick.addLines(between: [CGPoint(x: 6.5, y: 12.5), CGPoint(x: 8.5, y: 14.5), CGPoint(x: 11.5, y: 11.5)])
        let mouth = tick.copy(strokingWithWidth: 1.5, lineCap: .round, lineJoin: .round, miterLimit: 10)
        let aroundClip = CGPath(rect: CGRect(x: 5, y: 2, width: 8, height: 2), transform: nil)
        let board = CGPath(roundedRect: CGRect(x: 2, y: 2, width: 14, height: 15),
                           cornerWidth: 2.5, cornerHeight: 2.5, transform: nil)

        context.setFillColor(.black)
        context.addPath(board.subtracting(face).subtracting(mouth).subtracting(aroundClip))
        context.fillPath()
        fillRounded(CGRect(x: 6, y: 0, width: 6, height: 3), radius: 1, in: context)
    }

    private static func fillRounded(_ rect: CGRect, radius: CGFloat, in context: CGContext) {
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
    }

    private static func fillSlot(at origin: CGPoint, _ fill: Color, in context: CGContext) {
        context.setFillColor(color(fill))
        fillRounded(CGRect(origin: origin, size: CGSize(width: 31, height: 31)), radius: 9, in: context)
    }

    private static func fillCircles(_ centers: [CGPoint], radius: CGFloat, in context: CGContext) {
        for center in centers {
            context.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                           width: radius * 2, height: radius * 2))
        }
    }

    private static func color(_ color: Color) -> CGColor { NSColor(color).cgColor }
}
