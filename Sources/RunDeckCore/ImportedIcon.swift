import AppKit
import ImageIO
import UniformTypeIdentifiers

public struct ImportedIcon: Sendable {
    public internal(set) var id = UUID()
    public let png: Data

    static let extensions = ["png", "icns", "ico", "jpg", "jpeg", "tif", "tiff", "webp"]
    public static var supportedTypes: [UTType] {
        extensions.compactMap { UTType(filenameExtension: $0) }
    }

    public init(from file: URL) throws {
        try self.init(source: CGImageSourceCreateWithURL(file as CFURL, nil))
    }

    @MainActor
    public init(applicationAt file: URL) throws {
        guard file.pathExtension.lowercased() == "app",
              (try file.resourceValues(forKeys: [.isApplicationKey])).isApplication == true,
              let data = NSWorkspace.shared.icon(forFile: file.path).tiffRepresentation else {
            throw LaunchFailure.invalid(localized("Couldn’t import the selected app’s icon."))
        }
        try self.init(source: CGImageSourceCreateWithData(data as CFData, nil))
    }

    private init(source: CGImageSource?) throws {
        guard let source, CGImageSourceGetCount(source) > 0 else {
            throw LaunchFailure.invalid(localized("Couldn’t read the image. Choose a different icon file."))
        }

        // ICO and ICNS can contain several sizes. Extract the sharpest available representation.
        let index = (0..<CGImageSourceGetCount(source)).max { first, second in
            Self.width(of: source, index: first) < Self.width(of: source, index: second)
        } ?? 0
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 128
        ]
        let result = NSMutableData()
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary),
              let destination = CGImageDestinationCreateWithData(result, UTType.png.identifier as CFString, 1, nil) else {
            throw LaunchFailure.invalid(localized("Unsupported image format."))
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw LaunchFailure.invalid(localized("Couldn’t convert the icon."))
        }
        png = result as Data
    }

    private static func width(of source: CGImageSource, index: Int) -> Int {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        return properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
    }
}
