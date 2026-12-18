import AppKit

enum ProjectLink: String, CaseIterable {
    case coffee = "https://buymeacoffee.com/dongkkase"
    case repository = "https://github.com/dongkkase/RunDeck"
    case downloads = "https://github.com/dongkkase/RunDeck/releases/latest"

    var title: String {
        switch self {
        case .coffee: "커피 한 잔 후원하기"
        case .repository: "GitHub에서 보기"
        case .downloads: "최신 버전 다운로드"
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
            engine.warning = "링크를 열 수 없습니다. \(link.rawValue)"
            return
        }
    }
}
