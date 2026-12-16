import Foundation

struct WindowGroupMember: Codable, Hashable {
    let windowId: UInt32
    let processId: Int32
    let processLaunchTime: TimeInterval
}

struct WindowGroup: Codable, Equatable {
    let id: UUID
    var name: String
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

    private enum CodingKeys: String, CodingKey {
        case groups, assignments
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

    func group(of window: WindowGroupMember?) -> UUID? {
        window.flatMap { assignments[$0] }
    }

    func allows(_ window: WindowGroupMember?, in scope: WindowGroupScope) -> Bool {
        switch scope {
            case .all: return true
            case .ungrouped: return group(of: window) == nil
            case .group(let id): return group(of: window) == id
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

    mutating func remove(_ id: UUID) -> Bool {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return false }
        groups.remove(at: index)
        assignments = assignments.filter { $0.value != id }
        if scope == .group(id) { savedScope = .ungrouped }
        return true
    }

    func canUseName(_ name: String, for group: UUID?) -> Bool {
        availableName(name, excluding: group) != nil
    }

    mutating func assign(_ window: WindowGroupMember, to group: UUID?) {
        if let group, !groups.contains(where: { $0.id == group }) { return }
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
