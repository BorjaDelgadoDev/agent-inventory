// Writes the PNGs of an .iconset folder from AppIcon.drawTile. Run by build-app.sh; --dev adds the DEV band.
import AppKit

@main
enum MakeIcon {
    static func main() throws {
        let args = Array(CommandLine.arguments.dropFirst())
        guard args.count == 1 || (args.count == 2 && args[1] == "--dev") else {
            FileHandle.standardError.write(Data("usage: make-icon <folder.iconset> [--dev]\n".utf8))
            exit(64)
        }
        let dev = args.count == 2
        let folder = URL(fileURLWithPath: args[0])
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // No 16 and 32 px files: macOS 27 does not recognise the tile shape at those sizes and
        // puts the icon inside a grey frame. Without them it scales the 64 px one down.
        try png(pixels: 64, dev: dev).write(to: folder.appendingPathComponent("icon_32x32@2x.png"))
        for points in [128, 256, 512] {
            try png(pixels: points, dev: dev).write(to: folder.appendingPathComponent("icon_\(points)x\(points).png"))
            try png(pixels: points * 2, dev: dev).write(to: folder.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
        }
    }

    /// Apple's icon grid leaves a margin: the tile takes 824 of the 1024 points.
    private static func png(pixels: Int, dev: Bool) -> Data {
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let size = CGFloat(pixels), tile = size * 824 / 1024, margin = (size - tile) / 2
        context.translateBy(x: margin, y: size - margin)
        context.scaleBy(x: tile / 100, y: -tile / 100)
        AppIcon.drawTile(in: context, dev: dev)
        return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    }
}
