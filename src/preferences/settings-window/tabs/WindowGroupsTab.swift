import Cocoa

final class WindowGroupsTab: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private let table = NSTableView()
    private let scrollView = NSScrollView()
    private var listHeight: NSLayoutConstraint!
    private let ruleButton = NSButton(title: NSLocalizedString("Edit Rule…", comment: ""), target: nil, action: nil)
    private static let visibleRows = 6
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
        table.usesAlternatingRowBackgroundColors = false
        table.rowHeight = 28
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
        scrollView.documentView = table
        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        listHeight = scrollView.heightAnchor.constraint(equalToConstant: table.rowHeight + 4)
        emptyLabel.textColor = .secondaryLabelColor
        let addButton = NSButton(title: NSLocalizedString("New Window Group…", comment: ""), target: self, action: #selector(addGroup))
        renameButton.target = self
        renameButton.action = #selector(renameGroup)
        deleteButton.target = self
        deleteButton.action = #selector(deleteGroup)
        ruleButton.target = self
        ruleButton.action = #selector(editRule)
        let buttons = NSStackView(views: [addButton, renameButton, ruleButton, deleteButton])
        for view in [scrollView, emptyLabel, buttons] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            listHeight,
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
        let lastVisibleRow = min(groups.count, Self.visibleRows) - 1
        listHeight.constant = (lastVisibleRow >= 0 ? table.rect(ofRow: lastVisibleRow).maxY : table.rowHeight) + 4
        scrollView.hasVerticalScroller = groups.count > Self.visibleRows
        if groups.count <= Self.visibleRows { scrollView.contentView.scroll(to: .zero) }
        selectGroup(groups.first(where: { $0.id == selection })?.id ?? groups.first?.id)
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
        ruleButton.isEnabled = selectedGroup != nil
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

    @objc private func editRule() {
        guard let window, let group = selectedGroup else { return }
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("Edit Automatic Grouping Rule", comment: "")
        alert.informativeText = NSLocalizedString("Windows whose title contains this text join this group automatically. Manual moves take priority. Leave blank to turn the rule off.", comment: "")
        alert.addButton(withTitle: NSLocalizedString("OK", comment: ""))
        alert.addButton(withTitle: NSLocalizedString("Cancel", comment: "")).keyEquivalent = "\u{1b}"
        let field = NSTextField(string: group.titleContains ?? "")
        field.usesSingleLineMode = true
        field.frame.size = NSSize(width: 260, height: 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            let keyword = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            _ = WindowGroups.setTitleRule(group.id, keyword.isEmpty ? nil : keyword)
        }
    }

    @objc private func deleteGroup() {
        guard let window, let group = selectedGroup else { return }
        WindowGroupDeletePrompt.alert(for: group).beginSheetModal(for: window) { response in
            if response == .alertSecondButtonReturn { WindowGroups.remove(group.id) }
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { groups.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let group = groups[row]
        let label = NSTextField(labelWithString: group.name)
        label.lineBreakMode = .byTruncatingTail
        label.toolTip = group.name
        let texts = NSStackView(views: [label])
        texts.spacing = 10
        texts.alignment = .firstBaseline
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if let keyword = group.titleContains {
            let summary = String(format: NSLocalizedString("Title contains “%@”", comment: ""), keyword)
            let rule = NSTextField(labelWithString: summary)
            rule.textColor = .secondaryLabelColor
            rule.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            rule.lineBreakMode = .byTruncatingTail
            rule.toolTip = summary
            rule.setContentCompressionResistancePriority(.fittingSizeCompression, for: .horizontal)
            texts.addArrangedSubview(rule)
        }
        let cell = NSTableCellView()
        texts.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(texts)
        cell.textField = label
        NSLayoutConstraint.activate([
            texts.leadingAnchor.constraint(equalTo: cell.leadingAnchor),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor),
            texts.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateButtons()
    }
}
