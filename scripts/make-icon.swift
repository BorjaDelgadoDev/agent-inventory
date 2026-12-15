// Writes the PNGs of an .iconset folder from AppIcon.drawTile. Run by build-app.sh.
import AppKit

@main
enum MakeIcon {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            FileHandle.standardError.write(Data("usage: make-icon <folder.iconset>\n".utf8))
            exit(64)
        }
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // No 16 and 32 px files: macOS 27 does not recognise the tile shape at those sizes and
        // puts the icon inside a grey frame. Without them it scales the 64 px one down.
        try png(pixels: 64).write(to: folder.appendingPathComponent("icon_32x32@2x.png"))
        for points in [128, 256, 512] {
            try png(pixels: points).write(to: folder.appendingPathComponent("icon_\(points)x\(points).png"))
            try png(pixels: points * 2).write(to: folder.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
        }
    }

    /// Apple's icon grid leaves a margin: the tile takes 824 of the 1024 points.
    private static func png(pixels: Int) -> Data {
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let size = CGFloat(pixels), tile = size * 824 / 1024, margin = (size - tile) / 2
        context.translateBy(x: margin, y: size - margin)
        context.scaleBy(x: tile / 100, y: -tile / 100)
        AppIcon.drawTile(in: context)
        return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    }
}
