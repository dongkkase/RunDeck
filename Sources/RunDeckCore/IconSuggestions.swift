import Foundation

public enum IconChoice: Hashable, Sendable {
    case symbol(CommandIcon)
    case image(UUID)

    public init?(icon: CommandIcon?, customID: UUID?) {
        if let customID { self = .image(customID) }
        else if let icon { self = .symbol(icon) }
        else { return nil }
    }

    public var symbol: CommandIcon? {
        if case .symbol(let icon) = self { return icon }
        return nil
    }

    public var imageID: UUID? {
        if case .image(let id) = self { return id }
        return nil
    }
}

extension DeckEngine {
    // Count saved assignments, not run snapshots, unsaved edits or the hidden fallback symbol.
    public func frequentIcons(badges: Bool = false) -> [IconChoice] {
        var counts = [IconChoice: Int]()
        var order = [IconChoice]()
        func add(_ icon: CommandIcon?, _ customID: UUID?, _ badge: IconBadge?) {
            let choice = badges ? badge.map { IconChoice.symbol($0.icon) } : IconChoice(icon: icon, customID: customID)
            guard let choice else { return }
            if counts[choice] == nil { order.append(choice) }
            counts[choice, default: 0] += 1
        }
        for command in commands { add(command.icon, command.customIconID, command.subIcon) }
        for group in groups { add(group.icon, group.customIconID, group.subIcon) }
        return order.sorted { counts[$0, default: 0] > counts[$1, default: 0] }
    }
}

public struct ProjectIcon: Identifiable, Sendable {
    public let path: String
    public let image: ImportedIcon
    public var id: UUID { image.id }

    private static let skipped: Set<String> = [
        "node_modules", "pods", "carthage", "vendor", "build", "dist", "deriveddata", "target",
        "out", "coverage", "venv", "__pycache__", "bower_components", "packages-cache"
    ]
    private static let preferred: Set<String> = [
        "ios", "android", "macos", "app", "src", "main", "assets", "images", "icons",
        "resources", "res", "public", "web", "runner", "apps", "drawable"
    ]

    public static func discover(in folder: URL, existing: [UUID: URL] = [:],
                                pending: ImportedIcon? = nil) async -> [ProjectIcon] {
        let root = folder.standardizedFileURL.resolvingSymlinksInPath()
        guard root.isFileURL, root.path != "/", root.path != FileManager.default.homeDirectoryForCurrentUser.path else {
            return []
        }
        var results = [ProjectIcon]()
        var families = Set<String>()
        var thumbnails = Set<Data>()
        for candidate in candidates(in: root).sorted().prefix(128) {
            guard !Task.isCancelled else { return [] }
            guard !families.contains(candidate.family), let image = try? ImportedIcon(from: candidate.url) else { continue }
            families.insert(candidate.family)
            guard thumbnails.insert(image.png).inserted else { continue }
            results.append(ProjectIcon(path: candidate.path, image: image))
            if results.count == 12 { break }
        }
        guard !results.isEmpty else { return [] }

        // Reuse the saved thumbnail across commands without persisting the original file path.
        var matches = [Data: UUID]()
        if let pending { matches[pending.png] = pending.id }
        for (id, url) in existing {
            guard !Task.isCancelled else { return [] }
            if let data = try? Data(contentsOf: url), thumbnails.contains(data) {
                matches[data] = id
            }
        }
        return results.map { result in
            guard let id = matches[result.image.png] else { return result }
            var image = result.image
            image.id = id
            return ProjectIcon(path: result.path, image: image)
        }
    }

    // Bound the walk even in a monorepo, and never follow links into unrelated folders.
    private static func candidates(in root: URL) -> [Candidate] {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey]
        var assets = [(root, 0)]
        var other = [(URL, Int)]()
        var candidates = [Candidate]()
        var remaining = 8_000
        var visited = 0
        while visited < 300, remaining > 0, let (directory, depth) = assets.popLast() ?? other.popLast() {
            guard !Task.isCancelled else { return [] }
            visited += 1
            guard let entries = fm.enumerator(at: directory, includingPropertiesForKeys: Array(keys),
                                             options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]) else { continue }
            for case let file as URL in entries {
                guard !Task.isCancelled else { return [] }
                remaining -= 1
                if remaining < 0 { break }
                guard let values = try? file.resourceValues(forKeys: keys), values.isSymbolicLink != true else { continue }
                if values.isDirectory == true {
                    let name = file.lastPathComponent.lowercased()
                    let ext = file.pathExtension.lowercased()
                    guard depth < 10, !skipped.contains(name),
                          !["app", "framework", "bundle", "xcodeproj", "xcworkspace"].contains(ext) else { continue }
                    // Exhaust the known asset paths of all platforms before exploring arbitrary source trees.
                    if preferred.contains(name) || name.hasPrefix("mipmap") ||
                        ["appiconset", "iconset", "xcassets", "icon"].contains(ext) {
                        assets.append((file, depth + 1))
                    } else {
                        other.append((file, depth + 1))
                    }
                } else if values.isRegularFile == true, let size = values.fileSize, (1...32_000_000).contains(size),
                          let candidate = Candidate(file, depth: depth, size: size) {
                    candidates.append(candidate)
                }
            }
        }
        return candidates
    }

    private struct Candidate: Comparable {
        let url: URL
        let path: String
        let family: String
        let rank: Int
        let size: Int

        init?(_ url: URL, depth: Int, size: Int) {
            let ext = url.pathExtension.lowercased()
            guard ImportedIcon.extensions.contains(ext) else { return nil }
            let parent = url.deletingLastPathComponent()
            let name = url.deletingPathExtension().lastPathComponent.lowercased()
            let container = parent.lastPathComponent.lowercased()
            let catalog = container.hasSuffix(".appiconset") || container.hasSuffix(".iconset")
            let composer = container == "assets" && parent.deletingLastPathComponent().pathExtension.lowercased() == "icon"
            let launcher = name.hasPrefix("ic_launcher") || container.hasPrefix("mipmap")
            if catalog || launcher || composer || ext == "icns" || ["appicon", "app-icon", "app_icon", "icon"].contains(name) {
                rank = 0
            } else if ext == "ico" || name.contains("icon") || name.contains("logo") ||
                        name.contains("아이콘") || name.contains("로고") || container == "icons" {
                rank = 1
            } else if depth == 0 {
                rank = 2
            } else {
                return nil
            }
            self.url = url
            path = url.pathComponents.suffix(depth + 1).joined(separator: "/")
            self.size = size
            if catalog {
                family = parent.path
            } else if container.hasPrefix("mipmap") || container.hasPrefix("drawable") {
                family = parent.deletingLastPathComponent().appendingPathComponent(name).path
            } else {
                let base = name.replacingOccurrences(of: #"([-_]\d{2,4}(x\d+)?)?(@[123]x)?$"#, with: "", options: .regularExpression)
                family = parent.appendingPathComponent(base).path
            }
        }

        static func < (lhs: Candidate, rhs: Candidate) -> Bool {
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            if lhs.size != rhs.size { return lhs.size > rhs.size }
            return lhs.path < rhs.path
        }
    }
}
