import Cocoa

final class WindowGroupsTab: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private let table = NSTableView()
    private let emptyLabel = NSTextField(labelWithString: NSLocalizedString("No window groups yet.", comment: ""))
    private let renameButton = NSButton(title: NSLocalizedString("Rename…", comment: ""), target: nil, action: nil)
    private let deleteButton = NSButton(title: NSLocalizedString("Delete…", comment: ""), target: nil, action: nil)
    private var groups = [WindowGroup]()

    static func initTab() -> NSView {
        let width = SettingsWindow.contentWidth
        let mode = TableGroupView(width: width)
        let title = NSLocalizedString("Window Switcher Mode", comment: "")
        let control = LabelAndControl.makeSegmentedControl("windowSwitcherMode", WindowSwitcherModePreference.allCases)
        control.setAccessibilityLabel(title)
        mode.addRow(leftText: title, rightViews: control)
        let groups = TableGroupView(width: width)
        groups.addRow(secondaryViews: [WindowGroupsTab(frame: .zero)], secondaryViewsAlignment: .centerX)
        let section = NSStackView(views: [mode, groups])
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = TableGroupView.spacing
        return section
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("WindowGroupName"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.headerView = nil
        table.style = .inset
        table.usesAlternatingRowBackgroundColors = true
        table.rowHeight = 26
        table.backgroundColor = .clear
        table.setAccessibilityLabel(NSLocalizedString("Manage Window Groups", comment: ""))
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(renameClickedGroup)
        configureLayout()
        NotificationCenter.default.addObserver(self, selector: #selector(reloadGroups),
                                               name: WindowGroups.catalogueDidChange, object: nil)
        reloadGroups()
    }

    required init?(coder: NSCoder) {
        fatalError("Class only supports programmatic initialization")
    }

    private func configureLayout() {
        let scrollView = NSScrollView()
        scrollView.documentView = table
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .bezelBorder
        emptyLabel.textColor = .secondaryLabelColor
        let addButton = NSButton(title: NSLocalizedString("New Window Group…", comment: ""), target: self, action: #selector(addGroup))
        renameButton.target = self
        renameButton.action = #selector(renameGroup)
        deleteButton.target = self
        deleteButton.action = #selector(deleteGroup)
        let buttons = NSStackView(views: [addButton, renameButton, deleteButton])
        for view in [scrollView, emptyLabel, buttons] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.heightAnchor.constraint(equalToConstant: 200),
            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            buttons.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: 10),
            buttons.leadingAnchor.constraint(equalTo: leadingAnchor),
            buttons.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            buttons.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    private var selectedGroup: WindowGroup? {
        groups.indices.contains(table.selectedRow) ? groups[table.selectedRow] : nil
    }

    @objc private func reloadGroups() {
        let selection = selectedGroup?.id
        groups = WindowGroups.catalogue.groups
        table.reloadData()
        emptyLabel.isHidden = !groups.isEmpty
        selectGroup(selection)
    }

    private func selectGroup(_ id: UUID?) {
        if let row = groups.firstIndex(where: { $0.id == id }) {
            table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            table.scrollRowToVisible(row)
        } else {
            table.deselectAll(nil)
        }
        updateButtons()
    }

    private func updateButtons() {
        renameButton.isEnabled = selectedGroup != nil
        deleteButton.isEnabled = selectedGroup != nil
    }

    @objc private func addGroup() {
        guard let window else { return }
        WindowGroupNamePrompt().beginSheet(for: window) { [weak self] in self?.selectGroup($0) }
    }

    @objc private func renameClickedGroup() {
        guard table.clickedRow >= 0 else { return }
        renameGroup()
    }

    @objc private func renameGroup() {
        guard let window, let group = selectedGroup else { return }
        WindowGroupNamePrompt(group: group).beginSheet(for: window) { _ in }
    }

    @objc private func deleteGroup() {
        guard let window, let group = selectedGroup else { return }
        let alert = NSAlert()
        alert.messageText = String(format: NSLocalizedString("Delete window group “%@”?", comment: ""), group.name)
        alert.informativeText = NSLocalizedString("Its windows will move to Ungrouped Windows.", comment: "")
        alert.addButton(withTitle: NSLocalizedString("Cancel", comment: ""))
        alert.addButton(withTitle: NSLocalizedString("Delete", comment: "")).hasDestructiveAction = true
        alert.beginSheetModal(for: window) { response in
            if response == .alertSecondButtonReturn { WindowGroups.remove(group.id) }
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { groups.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let label = NSTextField(labelWithString: groups[row].name)
        label.lineBreakMode = .byTruncatingTail
        label.toolTip = groups[row].name
        let cell = NSTableCellView()
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        cell.textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateButtons()
    }
}
