import AppKit
import RunDeckCore

enum ProjectLink: String, CaseIterable {
    case coffee = "https://buymeacoffee.com/dongkkase"
    case repository = "https://github.com/dongkkase/RunDeck"
    case downloads = "https://github.com/dongkkase/RunDeck/releases/latest"

    var title: String {
        switch self {
        case .coffee: localized("Buy Me a Coffee")
        case .repository: localized("View on GitHub")
        case .downloads: localized("Download Latest Version")
        }
    }

    var symbol: String {
        switch self {
        case .coffee: "cup.and.saucer.fill"
        case .repository: "chevron.left.forwardslash.chevron.right"
        case .downloads: "arrow.down.circle"
        }
    }
}

extension Launcher {
    func openProjectLink(_ link: ProjectLink) {
        guard let url = URL(string: link.rawValue), openInBrowser(url) else {
            engine.warning = localized("Couldn’t open the link. \(link.rawValue)")
            return
        }
    }
}
