import AppKit
import SwiftUI

/// The box agent: a crate with eyes that looks up at its own lid.
///
/// Drawn in code so the menu bar, the panel and the bundle icon share one source.
/// `scripts/build-app.sh` compiles this file with `scripts/make-icon.swift` to write `AppIcon.icns`.
enum AppIcon {
    /// Single-colour version for the menu bar. macOS tints it to match the bar; VoiceOver reads `description`.
    static func menuBar(description: String) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            drawGlyph(in: context)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }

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

        context.setFillColor(color(Theme.accent))
        fillLid(CGRect(x: 19, y: 19, width: 62, height: 14), radius: 5, hinge: CGPoint(x: 78, y: 30), in: context)

        context.setFillColor(color(Theme.text))
        context.addPath(box(CGRect(x: 24, y: 45, width: 52, height: 36), top: 3, bottom: 9))
        context.fillPath()

        context.setFillColor(color(Theme.card))
        fillCircles([CGPoint(x: 39, y: 62), CGPoint(x: 61, y: 62)], radius: 8, in: context)
        context.setFillColor(color(Theme.text))
        fillCircles([CGPoint(x: 41.5, y: 59.5), CGPoint(x: 63.5, y: 59.5)], radius: 3, in: context)
    }

    /// Draws the menu bar glyph on an 18 × 18 grid with the origin at the top left.
    private static func drawGlyph(in context: CGContext) {
        context.setFillColor(.black)
        context.setStrokeColor(.black)
        fillLid(CGRect(x: 1.8, y: 1.7, width: 14.4, height: 3.2), radius: 1.2, hinge: CGPoint(x: 15.5, y: 3.7), in: context)

        let sides = CGMutablePath()
        sides.move(to: CGPoint(x: 3.2, y: 9))
        sides.addArc(tangent1End: CGPoint(x: 3.2, y: 16.2), tangent2End: CGPoint(x: 9, y: 16.2), radius: 2.4)
        sides.addArc(tangent1End: CGPoint(x: 14.8, y: 16.2), tangent2End: CGPoint(x: 14.8, y: 9), radius: 2.4)
        sides.addLine(to: CGPoint(x: 14.8, y: 9))
        context.addPath(sides)
        context.setLineWidth(1.4)
        context.setLineCap(.round)
        context.strokePath()

        fillCircles([CGPoint(x: 7.6, y: 11), CGPoint(x: 12, y: 11)], radius: 1.35, in: context)
    }

    /// The lid, lifted on one side around its hinge.
    private static func fillLid(_ rect: CGRect, radius: CGFloat, hinge: CGPoint, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: hinge.x, y: hinge.y)
        context.rotate(by: -9 * .pi / 180)
        context.translateBy(x: -hinge.x, y: -hinge.y)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
        context.restoreGState()
    }

    private static func fillCircles(_ centers: [CGPoint], radius: CGFloat, in context: CGContext) {
        for center in centers {
            context.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
    }

    private static func box(_ rect: CGRect, top: CGFloat, bottom: CGFloat) -> CGPath {
        let topLeft = CGPoint(x: rect.minX, y: rect.minY), topRight = CGPoint(x: rect.maxX, y: rect.minY)
        let bottomLeft = CGPoint(x: rect.minX, y: rect.maxY), bottomRight = CGPoint(x: rect.maxX, y: rect.maxY)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addArc(tangent1End: topRight, tangent2End: bottomRight, radius: top)
        path.addArc(tangent1End: bottomRight, tangent2End: bottomLeft, radius: bottom)
        path.addArc(tangent1End: bottomLeft, tangent2End: topLeft, radius: bottom)
        path.addArc(tangent1End: topLeft, tangent2End: topRight, radius: top)
        path.closeSubpath()
        return path
    }

    private static func color(_ color: Color) -> CGColor { NSColor(color).cgColor }
}
