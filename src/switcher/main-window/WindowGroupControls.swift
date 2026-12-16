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

    static func group(of window: Window) -> UUID? {
        catalogue.group(of: member(window), title: window.title)
    }

    static func allows(_ window: Window, in scope: WindowGroupScope) -> Bool {
        scope == .all || catalogue.allows(member(window), in: scope, title: window.title)
    }

    static func select(_ scope: WindowGroupScope) {
        guard let session = SwitcherSession.current, let current = session.windowGroupScope, current != scope else { return }
        catalogue.select(scope)
        session.windowGroupScope = catalogue.scope
        App.refreshUiAfterWindowGroupChange()
        save()
    }

    static func add(_ name: String, selectNewGroup: Bool = false, including member: WindowGroupMember? = nil) -> UUID? {
        guard let id = catalogue.add(name, selectNewGroup: selectNewGroup) else { return nil }
        if let member, isCurrent(member) { catalogue.assign(member, to: id) }
        saveCatalogueChange()
        return id
    }

    static func rename(_ id: UUID, to name: String) -> Bool {
        guard catalogue.rename(id, to: name) else { return false }
        saveCatalogueChange()
        return true
    }

    static func setTitleRule(_ id: UUID, _ titleContains: String?) -> Bool {
        guard catalogue.setTitleRule(id, titleContains) else { return false }
        saveCatalogueChange()
        return true
    }

    static func remove(_ id: UUID) {
        let currentMembers = Windows.list.compactMap { window in group(of: window) == id ? member(window) : nil }
        guard catalogue.remove(id, returningMembers: currentMembers) else { return }
        saveCatalogueChange()
    }

    static func assign(_ members: [WindowGroupMember], to group: UUID?) {
        let live = members.filter(isCurrent)
        guard !live.isEmpty else { return }
        live.forEach { catalogue.assign($0, to: group) }
        saveCatalogueChange()
    }

    private static func isCurrent(_ member: WindowGroupMember) -> Bool {
        Windows.byWindowId[member.windowId].map { Self.member($0) == member } ?? false
    }

    private static func saveCatalogueChange() {
        save()
        NotificationCenter.default.post(name: catalogueDidChange, object: nil)
        guard let session = SwitcherSession.current, session.windowGroupScope != nil else { return }
        session.windowGroupScope = catalogue.scope
        App.refreshUiAfterWindowGroupChange()
    }

    private static func save() {
        if let data = try? JSONEncoder().encode(catalogue) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

final class WindowGroupControls: NSObject {
    static let shared = WindowGroupControls()
    static let height: CGFloat = 24
    static let spacing: CGFloat = 8
    static let minimumWidth: CGFloat = 240
    private let ungrouped = NSLocalizedString("Ungrouped Windows", comment: "")
    private let bar = NSView()
    private let strip = NSScrollView()
    private lazy var addButton = makeActionButton("plus", title: NSLocalizedString("New Window Group…", comment: ""),
                                                  action: #selector(quickAddGroup))
    private lazy var addWindowsButton = makeActionButton("rectangle.on.rectangle", title: NSLocalizedString("Add Windows…", comment: ""),
                                                         action: #selector(addWindowsToGroup))
    private lazy var deleteButton = makeActionButton("minus", title: NSLocalizedString("Delete…", comment: ""),
                                                     action: #selector(quickDeleteGroup))
    private let document = NSView()
    private var groups = [WindowGroup]()
    private var tabs = [GroupTab]()
    private weak var lastSession: SwitcherSession?
    private var lastScope: WindowGroupScope?
    private var lastWidth: CGFloat?
    private var lastDirection: NSUserInterfaceLayoutDirection?
    private static let tabFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
    private static let selectedTabFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
    private static let tabPadding: CGFloat = 20
    private static let tabMaximumWidth: CGFloat = 180

    override init() {
        super.init()
        strip.documentView = document
        strip.drawsBackground = false
        strip.hasHorizontalScroller = true
        strip.autohidesScrollers = true
        strip.scrollerStyle = .overlay
        strip.horizontalScrollElasticity = .none
        strip.verticalScrollElasticity = .none
        strip.setAccessibilityLabel(NSLocalizedString("Window Groups", comment: ""))
        bar.addSubview(strip)
        bar.addSubview(addButton)
        bar.addSubview(addWindowsButton)
        bar.addSubview(deleteButton)
    }

    var view: NSView { bar }

    func prepare() {
        guard let session = SwitcherSession.current, let scope = session.windowGroupScope else { return }
        let groupsChanged = rebuildTabsIfNeeded()
        let direction = App.shared.userInterfaceLayoutDirection
        layoutBar(direction)
        let width = strip.contentSize.width
        updateActions(scope)
        let layoutChanged = groupsChanged || width != lastWidth || direction != lastDirection
        if layoutChanged {
            layoutTabs(width: width, direction: direction)
            lastWidth = width
            lastDirection = direction
        }
        for tab in tabs {
            let selected = tab.scope == scope
            tab.update(selected: selected, font: selected ? Self.selectedTabFont : Self.tabFont)
        }
        if layoutChanged || lastScope != scope || lastSession !== session {
            lastSession = session
            lastScope = scope
            if let selected = tabs.first(where: { $0.scope == scope }) {
                document.scrollToVisible(selected.frame)
            }
        }
    }

    private func layoutBar(_ direction: NSUserInterfaceLayoutDirection) {
        let buttonWidth: CGFloat = 24
        let gap: CGFloat = 4
        let actions = [addButton, addWindowsButton, deleteButton]
        let step = buttonWidth + gap
        let width = max(0, bar.bounds.width - CGFloat(actions.count) * step)
        let leftToRight = direction == .leftToRight
        let stripFrame = NSRect(x: leftToRight ? 0 : CGFloat(actions.count) * step,
                                y: 0, width: width, height: Self.height)
        if strip.frame != stripFrame { strip.frame = stripFrame }
        for (offset, button) in actions.enumerated() {
            let x = leftToRight ? width + gap + CGFloat(offset) * step : CGFloat(actions.count - offset - 1) * step
            let frame = NSRect(x: x, y: 0, width: buttonWidth, height: Self.height)
            if button.frame != frame { button.frame = frame }
        }
    }

    private func makeActionButton(_ symbol: String, title: String, action: Selector) -> NSButton {
        let button = BarActionButton(frame: .zero)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.target = self
        button.action = action
        button.toolTip = title
        button.setAccessibilityLabel(title)
        return button
    }

    private func group(in scope: WindowGroupScope) -> WindowGroup? {
        guard case .group(let id) = scope else { return nil }
        return groups.first { $0.id == id }
    }

    private func updateActions(_ scope: WindowGroupScope) {
        let color = Appearance.fontColor
        if addButton.contentTintColor != color {
            addButton.contentTintColor = color
            addWindowsButton.contentTintColor = color
            deleteButton.contentTintColor = color
        }
        let isCustomGroup = group(in: scope) != nil
        if deleteButton.isEnabled != isCustomGroup { deleteButton.isEnabled = isCustomGroup }
        if addWindowsButton.isEnabled != isCustomGroup { addWindowsButton.isEnabled = isCustomGroup }
    }

    @objc private func quickAddGroup() {
        let member = Windows.selectedWindow().flatMap(WindowGroups.member)
        withManagementSheet { panel, finish in
            WindowGroupNamePrompt(member: member).beginSheet(for: panel, selectNewGroup: true, onClose: finish) { _ in }
        }
    }

    @objc private func addWindowsToGroup() {
        guard let scope = SwitcherSession.current?.windowGroupScope, let group = group(in: scope) else { return }
        withManagementSheet { panel, finish in
            WindowGroupWindowPicker(group: group).present(on: panel) { members in
                WindowGroups.assign(members, to: group.id)
                finish()
            }
        }
    }

    @objc private func quickDeleteGroup() {
        guard let scope = SwitcherSession.current?.windowGroupScope, let group = group(in: scope) else { return }
        withManagementSheet { panel, finish in
            WindowGroupDeletePrompt.alert(for: group).beginSheetModal(for: panel) { response in
                if response == .alertSecondButtonReturn { WindowGroups.remove(group.id) }
                finish()
            }
        }
    }

    private func withManagementSheet(_ present: (TilesPanel, @escaping () -> Void) -> Void) {
        guard let session = SwitcherSession.current, session.gridIsPresented,
              !session.isManagingWindowGroups, let panel = TilesPanel.shared, panel.attachedSheet == nil else { return }
        session.forceDoNothingOnRelease = true
        session.isManagingWindowGroups = true
        session.repaints.cancel()
        if let repeatKey = KeyRepeatTimer.currentTimerShortcutName { KeyRepeatTimer.stopTimerForRepeatingKey(repeatKey) }
        // The switcher's event taps would otherwise send mouse clicks and Escape to the cards, not the sheet.
        CursorEvents.toggle(false)
        KeyboardEvents.updateEscapeAbsorptionTap()
        present(panel) { [weak session] in
            guard let session, SwitcherSession.current === session else { return }
            session.isManagingWindowGroups = false
            CursorEvents.toggle(true)
            KeyboardEvents.updateEscapeAbsorptionTap()
            if session.catalogueNeedsRefresh { App.refreshUiAfterWindowGroupChange() }
        }
    }

    private func rebuildTabsIfNeeded() -> Bool {
        let newGroups = WindowGroups.catalogue.groups
        guard tabs.isEmpty || groups != newGroups else { return false }
        groups = newGroups
        tabs.forEach { $0.removeFromSuperview() }
        tabs = [makeTab(.ungrouped, ungrouped)] + groups.map { makeTab(.group($0.id), $0.name) }
        tabs.forEach { document.addSubview($0) }
        return true
    }

    private func makeTab(_ scope: WindowGroupScope, _ title: String) -> GroupTab {
        GroupTab(scope, title: title, target: self, action: #selector(selectTab(_:)))
    }

    private func layoutTabs(width: CGFloat, direction: NSUserInterfaceLayoutDirection) {
        let widths = tabs.map { tab in
            let textWidth = (tab.name as NSString).size(withAttributes: [.font: Self.selectedTabFont]).width
            return min(width, Self.tabMaximumWidth, ceil(textWidth + Self.tabPadding))
        }
        let documentWidth = max(width, widths.reduce(0, +))
        document.setFrameSize(NSSize(width: documentWidth, height: Self.height))
        let leftToRight = direction == .leftToRight
        var x: CGFloat = 0
        for (tab, tabWidth) in zip(tabs, widths) {
            tab.frame = NSRect(x: leftToRight ? x : documentWidth - x - tabWidth, y: 0, width: tabWidth, height: Self.height)
            x += tabWidth
        }
    }

    @objc private func selectTab(_ tab: GroupTab) {
        guard let session = SwitcherSession.current, session.windowGroupScope != nil else { return }
        session.forceDoNothingOnRelease = true
        WindowGroups.select(tab.scope)
    }

    func assignmentMenu(for window: Window) -> NSMenu? {
        guard let session = SwitcherSession.current, session.windowGroupScope != nil,
              let member = WindowGroups.member(window) else { return nil }
        session.forceDoNothingOnRelease = true
        let menu = NSMenu()
        let assigned = WindowGroups.group(of: window)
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

    @objc private func moveWindow(_ item: NSMenuItem) {
        guard let move = item.representedObject as? Move else { return }
        WindowGroups.assign([move.member], to: move.group)
    }

    @objc private func createGroup(_ item: NSMenuItem) {
        guard let member = item.representedObject as? WindowGroupMember else { return }
        withManagementSheet { panel, finish in
            WindowGroupNamePrompt(member: member, alwaysInclude: true)
                .beginSheet(for: panel, selectNewGroup: true, onClose: finish) { _ in }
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

    private class BarActionButton: NSButton {
        override var acceptsFirstResponder: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    private final class GroupTab: BarActionButton {
        let scope: WindowGroupScope
        let name: String
        private var selected = false
        private var lastColor: NSColor?
        private static let centeredTitle: NSParagraphStyle = {
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byTruncatingTail
            return paragraph
        }()

        init(_ scope: WindowGroupScope, title: String, target: AnyObject, action: Selector) {
            self.scope = scope
            name = title
            super.init(frame: .zero)
            self.title = title
            self.target = target
            self.action = action
            isBordered = false
            alignment = .center
            cell?.lineBreakMode = .byTruncatingTail
            toolTip = title
            setAccessibilityRole(.radioButton)
            setAccessibilityLabel(title)
            setAccessibilityValue(0)
        }

        required init?(coder: NSCoder) { fatalError("Programmatic initialization only") }

        func update(selected: Bool, font: NSFont) {
            let color = selected ? Appearance.fontColor : Appearance.fontColor.withAlphaComponent(0.62)
            guard self.selected != selected || lastColor != color else { return }
            self.selected = selected
            lastColor = color
            attributedTitle = NSAttributedString(string: name, attributes: [
                .font: font, .foregroundColor: color, .paragraphStyle: Self.centeredTitle,
            ])
            setAccessibilityValue(selected ? 1 : 0)
            needsDisplay = true
        }

        override func draw(_ dirtyRect: NSRect) {
            super.draw(dirtyRect)
            guard selected else { return }
            let width = min(bounds.width, 22)
            let line = NSRect(x: (bounds.width - width) / 2, y: isFlipped ? bounds.height - 2 : 0, width: width, height: 2)
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: line, xRadius: 1, yRadius: 1).fill()
        }
    }

    private struct Move {
        let member: WindowGroupMember
        let group: UUID?
    }
}

enum WindowGroupDeletePrompt {
    static func alert(for group: WindowGroup) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = String(format: NSLocalizedString("Delete window group “%@”?", comment: ""), group.name)
        alert.informativeText = NSLocalizedString("Its windows will move to Ungrouped Windows.", comment: "")
        alert.addButton(withTitle: NSLocalizedString("Cancel", comment: "")).keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: NSLocalizedString("Delete", comment: "")).hasDestructiveAction = true
        return alert
    }
}

final class WindowGroupNamePrompt: NSObject, NSTextFieldDelegate {
    private let group: WindowGroup?
    private let member: WindowGroupMember?
    private let alwaysInclude: Bool
    private let includeBox = NSButton(checkboxWithTitle: NSLocalizedString("Include selected window", comment: ""),
                                      target: nil, action: nil)
    private let alert = NSAlert()
    private let field: NSTextField
    private let confirm: NSButton

    init(group: WindowGroup? = nil, member: WindowGroupMember? = nil, alwaysInclude: Bool = false) {
        self.group = group
        self.member = member
        self.alwaysInclude = alwaysInclude
        field = NSTextField(string: group?.name ?? "")
        alert.messageText = group == nil ? NSLocalizedString("New Window Group…", comment: "") : NSLocalizedString("Rename Window Group…", comment: "")
        alert.informativeText = NSLocalizedString("Enter a unique window group name.", comment: "")
        confirm = alert.addButton(withTitle: NSLocalizedString("OK", comment: ""))
        alert.addButton(withTitle: NSLocalizedString("Cancel", comment: "")).keyEquivalent = "\u{1b}"
        super.init()
        field.frame.size = NSSize(width: 260, height: 24)
        field.placeholderString = NSLocalizedString("Window Group Name", comment: "")
        field.delegate = self
        if member != nil, !alwaysInclude {
            let controls = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 55))
            field.frame = NSRect(x: 0, y: 31, width: 300, height: 24)
            includeBox.frame = NSRect(x: 0, y: 0, width: 300, height: 23)
            controls.addSubview(field)
            controls.addSubview(includeBox)
            alert.accessoryView = controls
        } else {
            alert.accessoryView = field
        }
        alert.window.initialFirstResponder = field
        updateValidity()
    }

    func beginSheet(for window: NSWindow, selectNewGroup: Bool = false,
                    onClose: @escaping () -> Void = {}, completion: @escaping (UUID) -> Void) {
        alert.beginSheetModal(for: window) { response in
            defer { onClose() }
            guard response == .alertFirstButtonReturn, let id = self.save(selectNewGroup: selectNewGroup) else { return }
            completion(id)
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        updateValidity()
    }

    private func updateValidity() {
        confirm.isEnabled = WindowGroups.catalogue.canUseName(field.stringValue, for: group?.id)
    }

    private func save(selectNewGroup: Bool = false) -> UUID? {
        if let group {
            return WindowGroups.rename(group.id, to: field.stringValue) ? group.id : nil
        }
        return WindowGroups.add(field.stringValue, selectNewGroup: selectNewGroup, including: alwaysInclude || includeBox.state == .on ? member : nil)
    }
}
