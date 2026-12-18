import Foundation

public struct LogSnapshot: Sendable {
    public let text: String
    public let size: UInt64
    public let truncated: Bool
}

// Only the visible tail is rendered. The original output stays intact on disk.
public enum LogReader {
    public static let limit = 256 * 1024

    public static func read(_ url: URL, unchangedSize: UInt64? = nil, limit: Int = limit) throws -> LogSnapshot? {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let size = try file.seekToEnd()
        if size == unchangedSize { return nil }
        let count = min(UInt64(max(0, limit)), size)
        try file.seek(toOffset: size - count)
        var bytes = try file.read(upToCount: Int(count)) ?? Data()
        if size > count {
            while let first = bytes.first, first & 0xc0 == 0x80 { bytes.removeFirst() }
        }
        let raw = String(decoding: bytes, as: UTF8.self)
        return LogSnapshot(text: clean(raw), size: size, truncated: size > count)
    }

    private static let escapes = try! NSRegularExpression(
        pattern: #"\x1B(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\)|[()][0-~]|[=>@-Z\\-_])"#
    )

    static func clean(_ text: String) -> String {
        var clean = text
        if text.utf8.contains(27) {
            clean = escapes.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text),
                                                       withTemplate: "")
        }
        guard clean.utf8.contains(13) else { return clean }
        // A bare CR updates a progress line. CRLF still delimits regular lines.
        return clean.replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.split(separator: "\r").last.map(String.init) ?? "" }
            .joined(separator: "\n")
    }
}
