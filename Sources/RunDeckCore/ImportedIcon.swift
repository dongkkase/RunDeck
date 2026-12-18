import AppKit
import ImageIO
import UniformTypeIdentifiers

public struct ImportedIcon {
    public let id = UUID()
    public let png: Data

    public static var supportedTypes: [UTType] {
        ["png", "icns", "ico", "jpg", "jpeg", "tiff", "webp"].compactMap { UTType(filenameExtension: $0) }
    }

    public init(from file: URL) throws {
        try self.init(source: CGImageSourceCreateWithURL(file as CFURL, nil))
    }

    @MainActor
    public init(applicationAt file: URL) throws {
        guard file.pathExtension.lowercased() == "app",
              (try file.resourceValues(forKeys: [.isApplicationKey])).isApplication == true,
              let data = NSWorkspace.shared.icon(forFile: file.path).tiffRepresentation else {
            throw LaunchFailure.invalid("선택한 앱의 아이콘을 가져올 수 없습니다.")
        }
        try self.init(source: CGImageSourceCreateWithData(data as CFData, nil))
    }

    private init(source: CGImageSource?) throws {
        guard let source, CGImageSourceGetCount(source) > 0 else {
            throw LaunchFailure.invalid("이미지를 읽을 수 없습니다. 다른 아이콘 파일을 선택하세요.")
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
            throw LaunchFailure.invalid("이 이미지 형식은 사용할 수 없습니다.")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw LaunchFailure.invalid("아이콘을 변환할 수 없습니다.")
        }
        png = result as Data
    }

    private static func width(of source: CGImageSource, index: Int) -> Int {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        return properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
    }
}
