import Foundation

public struct TerminalLine: Equatable, Sendable {
    public let text: String
    public let selected: Bool
    public let dimmed: Bool
    public let bold: Bool
}

public struct TerminalScreen: Equatable, Sendable {
    public let lines: [TerminalLine]
    public var selectedIndex: Int? { lines.firstIndex(where: \.selected) }

    // Only offer click-to-highlight for a numbered, arrow-driven list.
    // The user still explicitly confirms the highlighted item.
    public var numberedOptions: [Int] {
        guard let selectedIndex,
              lines[selectedIndex].text.trimmingCharacters(in: .whitespaces).hasPrefix(">") else { return [] }
        let indices = lines.indices.filter { index in
            let line = lines[index]
            return !line.dimmed && line.text.range(of: #"^\s*>?\s*[0-9]+[.)]\s+"#, options: .regularExpression) != nil
        }
        return indices.contains(selectedIndex) ? indices : []
    }

    public func steps(to row: Int) -> Int? {
        let indices = numberedOptions
        guard let selectedIndex, let from = indices.firstIndex(of: selectedIndex),
              let to = indices.firstIndex(of: row) else { return nil }
        return to - from
    }
}

public enum InputRequest: Equatable, Sendable {
    case menu(TerminalScreen)
    case line(secure: Bool)
    case keys

    public var isMenu: Bool {
        if case .menu = self { return true }
        return false
    }

    public var title: String { isMenu ? localized("Select an Option") : localized("Input Needed") }
}

public enum TerminalKey: Sendable {
    case up, down, left, right, home, end, pageUp, pageDown, enter, escape, tab, backspace, eof
    case character(Character)

    func sequence(application: Bool) -> String {
        let prefix = application ? "\u{1b}O" : "\u{1b}["
        switch self {
        case .up: return prefix + "A"
        case .down: return prefix + "B"
        case .right: return prefix + "C"
        case .left: return prefix + "D"
        case .home: return prefix + "H"
        case .end: return prefix + "F"
        case .pageUp: return "\u{1b}[5~"
        case .pageDown: return "\u{1b}[6~"
        case .enter: return "\r"
        case .escape: return "\u{1b}"
        case .tab: return "\t"
        case .backspace: return "\u{7f}"
        case .eof: return "\u{4}"
        case .character(let value): return String(value)
        }
    }
}

// Curses edits individual cells and redraws only the changed part of a menu.
// Keep that transient screen separate from the command's persistent transcript.
final class TerminalDecoder {
    static let rows = 12
    static let columns = 82

    private var grid: ScreenGrid?
    private var control: [UInt8] = []
    private(set) var applicationKeys = false
    var screen: TerminalScreen? { grid?.snapshot }

    func consume(_ bytes: Data) -> Data {
        if grid == nil, control.isEmpty, !bytes.contains(27) { return bytes }
        var transcript = Data()
        for byte in bytes {
            if !control.isEmpty {
                control.append(byte)
                guard control.count >= 2 else { continue }
                let start = control[1]
                if control.count <= 256 {
                    if start == 91 && (control.count == 2 || !(64...126).contains(byte)) { continue }
                    if (start == 40 || start == 41) && control.count == 2 { continue }
                    if start == 93 && byte != 7 && !(byte == 92 && control.dropLast().last == 27) { continue }
                }
                let sequence = String(decoding: control.dropFirst(), as: UTF8.self)
                let wasInMenu = grid != nil
                apply(sequence)
                if grid == nil && !wasInMenu {
                    transcript.append(contentsOf: control)
                }
                control.removeAll(keepingCapacity: true)
            } else if byte == 27 {
                control.append(byte)
            } else if let grid {
                grid.put(byte)
            } else {
                transcript.append(byte)
            }
        }
        return transcript
    }

    private func apply(_ sequence: String) {
        switch sequence {
        case "[?1049h", "[?1047h", "[?47h":
            grid = ScreenGrid(width: Self.columns, height: Self.rows)
        case "[?1049l", "[?1047l", "[?47l":
            grid = nil
            applicationKeys = false
        case "[?1h": applicationKeys = true
        case "[?1l": applicationKeys = false
        default: grid?.control(sequence)
        }
    }
}

private final class ScreenGrid {
    private struct Style: OptionSet {
        let rawValue: UInt8
        static let bold = Style(rawValue: 1)
        static let dim = Style(rawValue: 2)
        static let reverse = Style(rawValue: 4)
    }

    private struct Cell {
        var value = " "
        var style: Style = []
    }

    private let width: Int
    private let height: Int
    private let empty: [Cell]
    private var rows: [[Cell]]
    private var x = 0
    private var y = 0
    private var top = 0
    private var bottom: Int
    private var saved = (0, 0)
    private var style: Style = []
    private var pending: [UInt8] = []
    private var remaining = 0

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        bottom = height - 1
        empty = Array(repeating: Cell(), count: width)
        rows = Array(repeating: empty, count: height)
    }

    var snapshot: TerminalScreen {
        TerminalScreen(lines: rows.map { row in
            let used = row.prefix((row.lastIndex { $0.value != " " } ?? -1) + 1)
            let style = used.first { $0.value != " " }?.style ?? []
            return TerminalLine(text: used.map(\.value).joined(), selected: used.contains { $0.style.contains(.reverse) },
                                dimmed: style.contains(.dim), bold: style.contains(.bold))
        })
    }

    func put(_ byte: UInt8) {
        if remaining > 0 && byte & 0xc0 == 0x80 {
            pending.append(byte)
            remaining -= 1
            if remaining == 0 {
                write(String(decoding: pending, as: UTF8.self))
                pending.removeAll(keepingCapacity: true)
            }
            return
        }
        remaining = 0
        switch byte {
        case 8: x = max(0, x - 1)
        case 9: x = min(width - 1, (x / 8 + 1) * 8)
        case 10, 11, 12: nextLine()
        case 13: x = 0
        case 32...126: write(String(UnicodeScalar(byte)))
        case 194...244:
            remaining = byte < 224 ? 1 : (byte < 240 ? 2 : 3)
            pending = [byte]
        default: break
        }
    }

    private func write(_ text: String) {
        guard let scalar = text.unicodeScalars.first else { return }
        if scalar.properties.canonicalCombiningClass != .notReordered || scalar.properties.isVariationSelector {
            var previous = max(0, x - 1)
            if rows[y][previous].value.isEmpty { previous = max(0, previous - 1) }
            rows[y][previous].value += text
            return
        }
        let wide: Bool
        switch scalar.value {
        case 0x1100...0x115f, 0x2329...0x232a, 0x2e80...0xa4cf, 0xac00...0xd7a3,
             0xf900...0xfaff, 0xfe10...0xfe19, 0xfe30...0xfe6f, 0xff01...0xff60,
             0xffe0...0xffe6, 0x1f300...0x1faff, 0x20000...0x3fffd: wide = true
        default: wide = false
        }
        if x >= width || (wide && x == width - 1) { x = 0; nextLine() }
        rows[y][x] = Cell(value: text, style: style)
        x += 1
        if wide {
            rows[y][x] = Cell(value: "", style: style)
            x += 1
        }
    }

    private func nextLine() {
        if y == bottom { scroll(from: top, count: 1) }
        else { y = min(y + 1, height - 1) }
    }

    private func scroll(from first: Int, count: Int) {
        guard first <= bottom else { return }
        for _ in 0..<min(abs(count), bottom - first + 1) {
            rows.remove(at: count > 0 ? first : bottom)
            rows.insert(empty, at: count > 0 ? bottom : first)
        }
    }

    func control(_ code: String) {
        switch code {
        case "7", "[s": saved = (x, y); return
        case "8", "[u": (x, y) = saved; return
        case "D": nextLine(); return
        case "M":
            if y == top { scroll(from: top, count: -1) }
            else { y = max(0, y - 1) }
            return
        default: break
        }
        guard code.hasPrefix("["), !code.hasPrefix("[?"), let action = code.last else { return }
        let values = code.dropFirst().dropLast().split(separator: ";", omittingEmptySubsequences: false)
            .map { max(0, min(9999, Int($0) ?? 0)) }
        let first = values.first ?? 0
        let n = max(first, 1)
        let second = values.count > 1 ? values[1] : 0
        x = min(x, width - 1)
        switch action {
        case "A": y = max(0, y - n)
        case "B": y = min(height - 1, y + n)
        case "C": x = min(width - 1, x + n)
        case "D": x = max(0, x - n)
        case "E": y = min(height - 1, y + n); x = 0
        case "F": y = max(0, y - n); x = 0
        case "G", "\u{60}": x = min(width - 1, n - 1)
        case "d": y = min(height - 1, n - 1)
        case "H", "f": y = min(height - 1, n - 1); x = min(width - 1, max(0, second - 1))
        case "K": erase(first)
        case "J":
            if first >= 2 { rows = Array(repeating: empty, count: height) }
            else {
                erase(first)
                let range = first == 1 ? 0..<y : (y + 1)..<height
                for i in range { rows[i] = empty }
            }
        case "X":
            for i in x..<min(width, x + n) { rows[y][i] = Cell() }
        case "P", "@":
            let count = min(n, width - x)
            rows[y].removeSubrange(action == "P" ? x..<(x + count) : (width - count)..<width)
            rows[y].insert(contentsOf: empty.prefix(count), at: action == "P" ? width - count : x)
        case "S", "T": scroll(from: top, count: action == "S" ? n : -n)
        case "L", "M": scroll(from: y, count: action == "M" ? n : -n)
        case "r":
            top = min(n - 1, height - 1)
            bottom = max(top, min(height - 1, second == 0 ? height - 1 : second - 1))
            x = 0
            y = 0
        case "m":
            for value in values.isEmpty ? [0] : values {
                switch value {
                case 0: style = []
                case 1: style.insert(.bold)
                case 2: style.insert(.dim)
                case 7: style.insert(.reverse)
                case 22: style.subtract([.bold, .dim])
                case 27: style.remove(.reverse)
                default: break
                }
            }
        default: break
        }
    }

    private func erase(_ mode: Int) {
        let start = mode == 0 ? x : 0
        let end = mode == 1 ? x + 1 : width
        for index in start..<end { rows[y][index] = Cell() }
    }
}
