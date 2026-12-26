import Foundation

public struct DeckGroup: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var name: String
    private var baseIcon: CommandIcon?
    private var iconVariant: String?
    public var icon: CommandIcon? {
        get { iconVariant.flatMap(CommandIcon.init(rawValue:)) ?? baseIcon }
        set {
            baseIcon = newValue?.isOriginal == false ? .folder : newValue
            iconVariant = newValue?.isOriginal == false ? newValue?.rawValue : nil
        }
    }
    public var iconTint: IconTint?
    public var customIconID: UUID?
    public var subIcon: IconBadge?
    public var collapsed = false

    private enum CodingKeys: String, CodingKey {
        case id, name, customIconID, collapsed
        case baseIcon = "icon"
        case iconVariant, iconTint, subIcon
    }

    public init(name: String = "") { self.name = name }

    func hasName(_ name: String) -> Bool {
        self.name.localizedCaseInsensitiveCompare(name) == .orderedSame
    }
}

public enum GroupFilter: Hashable {
    case all, favorites, ungrouped, group(UUID)
}

public enum CommandPlacement: Equatable {
    case before(UUID)
    case after(UUID)
    case endOfGroup(UUID?)
}

public struct CommandSection {
    public let group: DeckGroup?
    public let title: String
    public let commands: [DeckCommand]
    public let collapsed: Bool
}

extension DeckEngine {
    public func sections(matching query: String, filter: GroupFilter = .all) -> [CommandSection] {
        let searching = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let groupsByID = Dictionary(uniqueKeysWithValues: groups.map { ($0.id, $0) })
        let matches = commands.filter { command in
            let group = command.groupID.flatMap { groupsByID[$0] }
            return !searching || command.matches(query, groupName: group?.name)
        }

        if filter == .favorites {
            let favorites = matches.filter(\.pinned)
            return favorites.isEmpty ? [] :
                [CommandSection(group: nil, title: localized("Favorites"), commands: favorites, collapsed: false)]
        }

        let buckets = Dictionary(grouping: matches) { command in
            command.groupID.flatMap { groupsByID[$0]?.id }
        }
        var sections: [CommandSection] = []
        for group in groups where filter == .all || filter == .group(group.id) {
            let rows = buckets[group.id] ?? []
            if searching && rows.isEmpty { continue }
            sections.append(CommandSection(group: group, title: group.name, commands: rows,
                                           collapsed: !searching && filter == .all && group.collapsed))
        }
        if (filter == .all || filter == .ungrouped), let other = buckets[nil] {
            sections.append(CommandSection(group: nil, title: groups.isEmpty ? localized("Commands") : localized("No Group"),
                                           commands: other, collapsed: false))
        }
        return sections
    }
}
