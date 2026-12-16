import Foundation

struct WindowGroupMember: Codable, Hashable {
    let windowId: UInt32
    let processId: Int32
    let processLaunchTime: TimeInterval
}

struct WindowGroup: Codable, Equatable {
    let id: UUID
    var name: String
    var titleContains: String? = nil
}

enum WindowGroupScope: Codable, Equatable {
    case all
    case ungrouped
    case group(UUID)
}

enum WindowGroupStep {
    case previous
    case next
}

enum WindowGroupCardShortcut: String, CaseIterable {
    case previous = "previousCardInGroupShortcut"
    case next = "nextCardInGroupShortcut"

    var keyEquivalent: String { self == .previous ? "[" : "]" }

    static func isAvailable(in scope: WindowGroupScope?, gridIsPresented: Bool) -> Bool {
        gridIsPresented && scope != nil
    }
}

struct WindowGroupCatalogue: Codable {
    private(set) var groups = [WindowGroup]()
    private var savedScope: WindowGroupScope = .ungrouped
    private var assignments = [WindowGroupMember: UUID]()
    private var ungroupedOverrides: Set<WindowGroupMember>?

    private enum CodingKeys: String, CodingKey {
        case groups, assignments, ungroupedOverrides
        case savedScope = "scope"
    }

    var scope: WindowGroupScope { savedScope == .all ? .ungrouped : savedScope }

    var scopes: [WindowGroupScope] { [.ungrouped] + groups.map { .group($0.id) } }

    func scope(after step: WindowGroupStep) -> WindowGroupScope {
        let scopes = scopes
        let index = scopes.firstIndex(of: scope) ?? 0
        let offset = step == .next ? 1 : -1
        return scopes[(index + offset + scopes.count) % scopes.count]
    }

    func group(of window: WindowGroupMember?, title: String = "") -> UUID? {
        guard let window else { return nil }
        if let manual = assignments[window] { return manual }
        guard ungroupedOverrides?.contains(window) != true, !title.isEmpty else { return nil }
        return groups.first { group in
            group.titleContains.map { title.localizedCaseInsensitiveContains($0) } ?? false
        }?.id
    }

    func allows(_ window: WindowGroupMember?, in scope: WindowGroupScope, title: String = "") -> Bool {
        switch scope {
            case .all: return true
            case .ungrouped: return group(of: window, title: title) == nil
            case .group(let id): return group(of: window, title: title) == id
        }
    }

    mutating func select(_ newScope: WindowGroupScope) {
        if case .group(let id) = newScope, !groups.contains(where: { $0.id == id }) { return }
        savedScope = newScope == .all ? .ungrouped : newScope
    }

    mutating func add(_ name: String, selectNewGroup: Bool = false) -> UUID? {
        guard let name = availableName(name) else { return nil }
        let id = UUID()
        groups.append(WindowGroup(id: id, name: name))
        if selectNewGroup { select(.group(id)) }
        return id
    }

    mutating func rename(_ id: UUID, to name: String) -> Bool {
        guard let index = groups.firstIndex(where: { $0.id == id }),
              let name = availableName(name, excluding: id) else { return false }
        groups[index].name = name
        return true
    }

    mutating func setTitleRule(_ id: UUID, _ titleContains: String?) -> Bool {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return false }
        let text = titleContains?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.contains(where: \.isNewline) else { return false }
        groups[index].titleContains = text.isEmpty ? nil : text
        return true
    }

    mutating func remove(_ id: UUID, returningMembers: [WindowGroupMember] = []) -> Bool {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return false }
        groups.remove(at: index)
        let returned = assignments.lazy.filter { $0.value == id }.map { $0.key }
        ungroupedOverrides = (ungroupedOverrides ?? []).union(returned).union(returningMembers)
        assignments = assignments.filter { $0.value != id }
        if scope == .group(id) { savedScope = .ungrouped }
        return true
    }

    func canUseName(_ name: String, for group: UUID?) -> Bool {
        availableName(name, excluding: group) != nil
    }

    mutating func assign(_ window: WindowGroupMember, to group: UUID?) {
        if let group {
            guard groups.contains(where: { $0.id == group }) else { return }
            ungroupedOverrides?.remove(window)
        } else {
            if ungroupedOverrides == nil { ungroupedOverrides = [] }
            ungroupedOverrides?.insert(window)
        }
        assignments[window] = group
    }

    private func availableName(_ name: String, excluding existing: UUID? = nil) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.rangeOfCharacter(from: .newlines) == nil,
              !groups.contains(where: { $0.id != existing && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame })
        else { return nil }
        return name
    }
}
