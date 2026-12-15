import Cocoa

enum WindowGroups {
    static let catalogueDidChange = Notification.Name("windowGroupCatalogueDidChange")
    private static let key = "windowGroupCatalogue"
    private(set) static var catalogue = UserDefaults.standard.data(forKey: key)
        .flatMap { try? JSONDecoder().decode(WindowGroupCatalogue.self, from: $0) } ?? WindowGroupCatalogue()

    static var activeScope: WindowGroupScope? {
        Preferences.windowSwitcherMode == .grouped ? catalogue.scope : nil
    }

    static func applyMode() {
        guard let session = SwitcherSession.current else { return }
        session.windowGroupScope = activeScope
        App.refreshUiAfterWindowGroupChange()
    }

    static func member(_ window: Window) -> WindowGroupMember? {
        guard let id = window.cgWindowId, !window.isWindowlessApp,
              let launched = window.application.processLaunchTime else { return nil }
        return WindowGroupMember(windowId: id, processId: window.application.pid, processLaunchTime: launched)
    }

    static func allows(_ window: Window, in scope: WindowGroupScope) -> Bool {
        scope == .all || catalogue.allows(member(window), in: scope)
    }

    static func select(_ scope: WindowGroupScope) {
        guard let session = SwitcherSession.current, let current = session.windowGroupScope, current != scope else { return }
        catalogue.select(scope)
        session.windowGroupScope = catalogue.scope
        App.refreshUiAfterWindowGroupChange()
        save()
    }

    static func add(_ name: String) -> UUID? {
        guard let id = catalogue.add(name) else { return nil }
        saveCatalogueChange()
        return id
    }

    static func rename(_ id: UUID, to name: String) -> Bool {
        guard catalogue.rename(id, to: name) else { return false }
        saveCatalogueChange()
        return true
    }

    static func remove(_ id: UUID) {
        guard catalogue.remove(id) else { return }
        saveCatalogueChange()
        if let session = SwitcherSession.current, session.windowGroupScope == .group(id) {
            session.windowGroupScope = WindowGroupScope.all
            App.refreshUiAfterWindowGroupChange()
        }
    }

    static func assign(_ member: WindowGroupMember, to group: UUID?) {
        guard let window = Windows.byWindowId[member.windowId], Self.member(window) == member else { return }
        catalogue.assign(member, to: group)
        save()
    }

    private static func saveCatalogueChange() {
        save()
        NotificationCenter.default.post(name: catalogueDidChange, object: nil)
    }

    private static func save() {
        if let data = try? JSONEncoder().encode(catalogue) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

final class WindowGroupControls: NSObject {
    static let shared = WindowGroupControls()
    static let height: CGFloat = 25
    static let spacing: CGFloat = 9
    static let minimumWidth: CGFloat = 190
    private let all = NSLocalizedString("All Windows", comment: "")
    private let ungrouped = NSLocalizedString("Ungrouped Windows", comment: "")
    private lazy var picker: NSButton = {
        let button = NSButton(title: "", target: self, action: #selector(showGroups(_:)))
        button.bezelStyle = .rounded
        button.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
        button.imagePosition = .imageTrailing
        button.cell?.lineBreakMode = .byTruncatingTail
        return button
    }()

    var view: NSView { picker }

    func prepare() {
        let scope = SwitcherSession.current?.windowGroupScope ?? .all
        let label = String(format: NSLocalizedString("Window Group · %@", comment: ""), scopeTitle(scope))
        if picker.title != label {
            picker.title = label
            picker.setAccessibilityLabel(label)
            picker.toolTip = label
        }
    }

    @objc private func showGroups(_ sender: NSButton) {
        guard let session = SwitcherSession.current, let scope = session.windowGroupScope else { return }
        session.forceDoNothingOnRelease = true
        let menu = NSMenu()
        for option in WindowGroups.catalogue.scopes {
            let item = addAction(scopeTitle(option), #selector(selectGroup(_:)), option, to: menu)
            item.state = scope == option ? .on : .off
        }
        menu.addItem(.separator())
        addAction(NSLocalizedString("New Window Group…", comment: ""), #selector(createGroup(_:)), nil, to: menu)
        if case .group(let id) = scope {
            addAction(NSLocalizedString("Rename Window Group…", comment: ""), #selector(renameGroup(_:)), id, to: menu)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.minY), in: sender)
    }

    func assignmentMenu(for window: Window) -> NSMenu? {
        guard let session = SwitcherSession.current, session.windowGroupScope != nil,
              let member = WindowGroups.member(window) else { return nil }
        session.forceDoNothingOnRelease = true
        let menu = NSMenu()
        let assigned = WindowGroups.catalogue.group(of: member)
        for group in WindowGroups.catalogue.groups {
            let item = addAction(group.name, #selector(moveWindow(_:)), Move(member: member, group: group.id), to: menu)
            item.state = group.id == assigned ? .on : .off
        }
        if assigned != nil {
            addAction(NSLocalizedString("Remove from Window Group", comment: ""),
                      #selector(moveWindow(_:)), Move(member: member, group: nil), to: menu)
        }
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        addAction(NSLocalizedString("Move Window to New Group…", comment: ""),
                  #selector(createGroup(_:)), member, to: menu)
        return menu
    }

    @objc private func selectGroup(_ item: NSMenuItem) {
        guard let scope = item.representedObject as? WindowGroupScope else { return }
        WindowGroups.select(scope)
    }

    @objc private func moveWindow(_ item: NSMenuItem) {
        guard let move = item.representedObject as? Move else { return }
        WindowGroups.assign(move.member, to: move.group)
        App.refreshUiAfterWindowGroupChange()
    }

    @objc private func createGroup(_ item: NSMenuItem) {
        let member = item.representedObject as? WindowGroupMember
        App.hideUi(afterDismissal: {
            App.shared.activate(ignoringOtherApps: true)
            guard let id = WindowGroupNamePrompt().runModal(), let member else { return }
            WindowGroups.assign(member, to: id)
        })
    }

    @objc private func renameGroup(_ item: NSMenuItem) {
        guard let id = item.representedObject as? UUID,
              let group = WindowGroups.catalogue.groups.first(where: { $0.id == id }) else { return }
        App.hideUi(afterDismissal: {
            App.shared.activate(ignoringOtherApps: true)
            _ = WindowGroupNamePrompt(group: group).runModal()
        })
    }

    private func scopeTitle(_ scope: WindowGroupScope) -> String {
        switch scope {
            case .all: return all
            case .ungrouped: return ungrouped
            case .group(let id): return WindowGroups.catalogue.groups.first { $0.id == id }?.name ?? all
        }
    }

    @discardableResult
    private func addAction(_ title: String, _ action: Selector, _ payload: Any?, to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = payload
        menu.addItem(item)
        return item
    }

    private struct Move {
        let member: WindowGroupMember
        let group: UUID?
    }
}

final class WindowGroupNamePrompt: NSObject, NSTextFieldDelegate {
    private let group: WindowGroup?
    private let alert = NSAlert()
    private let field: NSTextField
    private let confirm: NSButton

    init(group: WindowGroup? = nil) {
        self.group = group
        field = NSTextField(string: group?.name ?? "")
        alert.messageText = group == nil ? NSLocalizedString("New Window Group…", comment: "") : NSLocalizedString("Rename Window Group…", comment: "")
        alert.informativeText = NSLocalizedString("Enter a unique window group name.", comment: "")
        confirm = alert.addButton(withTitle: NSLocalizedString("OK", comment: ""))
        alert.addButton(withTitle: NSLocalizedString("Cancel", comment: ""))
        super.init()
        field.frame.size = NSSize(width: 260, height: 24)
        field.placeholderString = NSLocalizedString("Window Group Name", comment: "")
        field.delegate = self
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        updateValidity()
    }

    func runModal() -> UUID? {
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return save()
    }

    func beginSheet(for window: NSWindow, completion: @escaping (UUID) -> Void) {
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn, let id = self.save() else { return }
            completion(id)
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        updateValidity()
    }

    private func updateValidity() {
        confirm.isEnabled = WindowGroups.catalogue.canUseName(field.stringValue, for: group?.id)
    }

    private func save() -> UUID? {
        if let group {
            return WindowGroups.rename(group.id, to: field.stringValue) ? group.id : nil
        }
        return WindowGroups.add(field.stringValue)
    }
}
