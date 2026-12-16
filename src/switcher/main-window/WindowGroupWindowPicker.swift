import Cocoa

/// A snapshot of eligible cards across all groups. Search narrows the view, not the pending choices.
final class WindowGroupWindowPicker: NSObject, NSSearchFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private struct Candidate {
        let member: WindowGroupMember
        let label: String
    }

    private let alert = NSAlert()
    private let search = NSSearchField()
    private let table = NSTableView()
    private let emptyLabel = NSTextField(labelWithString: NSLocalizedString("No Window", comment: ""))
    private let confirm: NSButton
    private let candidates: [Candidate]
    private var filtered: [Candidate]
    private var chosen = Set<WindowGroupMember>()

    init(group: WindowGroup) {
        let filters = WindowFilters.snapshot()
        candidates = Windows.list.compactMap { window in
            guard Windows.shouldShowTheUser(window, filters), let member = WindowGroups.member(window) else { return nil }
            let previous = WindowGroups.group(of: window)
            guard previous != group.id else { return nil }
            let app = window.application.localizedName
            let oldGroup = WindowGroups.catalogue.groups.first { $0.id == previous }?.name
            let parts = [Optional(window.title), app == window.title ? nil : app, oldGroup].compactMap { $0 }.filter { !$0.isEmpty }
            return Candidate(member: member, label: parts.joined(separator: " · "))
        }
        filtered = candidates
        alert.messageText = NSLocalizedString("Add Windows…", comment: "")
        alert.informativeText = NSLocalizedString("Selected windows will move here from their previous groups.", comment: "")
        confirm = alert.addButton(withTitle: NSLocalizedString("Add", comment: ""))
        alert.addButton(withTitle: NSLocalizedString("Cancel", comment: "")).keyEquivalent = "\u{1b}"
        super.init()
        configureViews()
        updateSelection()
    }

    func present(on panel: NSWindow, completion: @escaping ([WindowGroupMember]) -> Void) {
        alert.beginSheetModal(for: panel) { response in
            completion(response == .alertFirstButtonReturn ? Array(self.chosen) : [])
        }
    }

    private func configureViews() {
        let width: CGFloat = 415
        let controls = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 268))
        search.frame = NSRect(x: 0, y: 240, width: width, height: 24)
        search.placeholderString = NSLocalizedString("Search", comment: "")
        search.delegate = self
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Window"))
        table.addTableColumn(column)
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.headerView = nil
        table.style = .inset
        table.rowHeight = 26
        table.selectionHighlightStyle = .none
        table.dataSource = self
        table.delegate = self
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: width, height: 232))
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        emptyLabel.frame = NSRect(x: 0, y: 104, width: width, height: 22)
        emptyLabel.alignment = .center
        emptyLabel.textColor = .secondaryLabelColor
        controls.addSubview(scroll)
        controls.addSubview(emptyLabel)
        controls.addSubview(search)
        alert.accessoryView = controls
        alert.window.initialFirstResponder = search
    }

    func numberOfRows(in tableView: NSTableView) -> Int { filtered.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let candidate = filtered[row]
        let check = NSButton(checkboxWithTitle: candidate.label, target: self, action: #selector(toggleWindow(_:)))
        check.cell?.lineBreakMode = .byTruncatingTail
        check.toolTip = candidate.label
        check.state = chosen.contains(candidate.member) ? .on : .off
        check.tag = row
        return check
    }

    func controlTextDidChange(_ notification: Notification) {
        let terms = search.stringValue.split(whereSeparator: \.isWhitespace)
        filtered = terms.isEmpty ? candidates : candidates.filter { candidate in
            terms.allSatisfy { candidate.label.localizedCaseInsensitiveContains($0) }
        }
        table.reloadData()
        updateSelection()
    }

    @objc private func toggleWindow(_ sender: NSButton) {
        guard filtered.indices.contains(sender.tag) else { return }
        let member = filtered[sender.tag].member
        if sender.state == .on { chosen.insert(member) } else { chosen.remove(member) }
        updateSelection()
    }

    private func updateSelection() {
        confirm.isEnabled = !chosen.isEmpty
        emptyLabel.isHidden = !filtered.isEmpty
    }
}
