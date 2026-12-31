import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated enum CoverImage {
    static let maximumBytes = 5 * 1024 * 1024

    static func decode(_ data: Data, pixels: Int) -> CGImage? {
        guard data.count <= maximumBytes,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              [UTType.jpeg.identifier, UTType.png.identifier].contains(type) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { return nil }
        return image
    }

    @concurrent
    static func render(_ data: Data, thumbnail: Bool) async -> CGImage? {
        decode(data, pixels: thumbnail ? 640 : 3072)
    }
}
