import XCTest

final class WindowGroupCatalogueTests: XCTestCase {
    private let editor = WindowGroupMember(windowId: 10, processId: 42, processLaunchTime: 100)
    private let otherEditor = WindowGroupMember(windowId: 11, processId: 42, processLaunchTime: 100)

    func testShortcutOrderMatchesThePickerAndWrapsAtBothEnds() throws {
        var catalogue = WindowGroupCatalogue()
        XCTAssertEqual(catalogue.scope(after: .previous), .ungrouped)
        let first = try XCTUnwrap(catalogue.add("Projects"))
        let last = try XCTUnwrap(catalogue.add("Communication"))
        XCTAssertEqual(catalogue.scope(after: .previous), .group(last))
        for scope in [WindowGroupScope.group(first), .group(last), .ungrouped] {
            XCTAssertEqual(catalogue.scope(after: .next), scope)
            catalogue.select(scope)
        }
        catalogue.select(.group(last))
        XCTAssertEqual(catalogue.scope(after: .previous), .group(first))
    }

    func testCardShortcutsRequireAPresentedGroupedSwitcher() {
        XCTAssertFalse(WindowGroupCardShortcut.isAvailable(in: nil, gridIsPresented: false))
        XCTAssertFalse(WindowGroupCardShortcut.isAvailable(in: nil, gridIsPresented: true))
        XCTAssertFalse(WindowGroupCardShortcut.isAvailable(in: .ungrouped, gridIsPresented: false))
        XCTAssertTrue(WindowGroupCardShortcut.isAvailable(in: .ungrouped, gridIsPresented: true))
        XCTAssertTrue(WindowGroupCardShortcut.isAvailable(in: .group(UUID()), gridIsPresented: true))
    }

    func testLegacyAllWindowsScopeRestoresAsUngrouped() throws {
        let data = Data(#"{"groups":[],"scope":{"all":{}},"assignments":[]}"#.utf8)
        let restored = try JSONDecoder().decode(WindowGroupCatalogue.self, from: data)
        XCTAssertEqual(restored.scope, .ungrouped)
        XCTAssertEqual(restored.scopes, [.ungrouped])
    }

    func testQuickAddSelectsNewGroupButDoesNotMoveWindows() throws {
        var catalogue = WindowGroupCatalogue()
        let original = try XCTUnwrap(catalogue.add("Original"))
        catalogue.assign(editor, to: original)
        let new = try XCTUnwrap(catalogue.add("New", selectNewGroup: true))
        XCTAssertEqual(catalogue.scope, .group(new))
        XCTAssertEqual(catalogue.group(of: editor), original)
        XCTAssertNil(catalogue.add("New", selectNewGroup: true))
        XCTAssertEqual(catalogue.scope, .group(new))
        XCTAssertTrue(catalogue.remove(new))
        XCTAssertEqual(catalogue.scope, .ungrouped)
    }

    func testTitleRulesAreOptInAndPersistAcrossNewWindowIdentities() throws {
        var catalogue = WindowGroupCatalogue()
        let a = try XCTUnwrap(catalogue.add("Development"))
        let b = try XCTUnwrap(catalogue.add("Other"))
        XCTAssertNil(catalogue.group(of: editor, title: "IDEA - project"))
        XCTAssertTrue(catalogue.setTitleRule(a, "  PROJECT  "))
        XCTAssertTrue(catalogue.setTitleRule(b, "IDEA"))
        XCTAssertEqual(catalogue.group(of: editor, title: "IDEA - project"), a)
        XCTAssertNil(catalogue.group(of: nil, title: "IDEA - project"))
        catalogue.assign(editor, to: b)
        XCTAssertEqual(catalogue.group(of: editor, title: "IDEA - project"), b)
        catalogue.assign(editor, to: nil)
        XCTAssertNil(catalogue.group(of: editor, title: "IDEA - project"))
        let data = try JSONEncoder().encode(catalogue)
        var restored = try JSONDecoder().decode(WindowGroupCatalogue.self, from: data)
        XCTAssertNil(restored.group(of: editor, title: "IDEA - project"))
        XCTAssertEqual(restored.group(of: otherEditor, title: "IDEA - project"), a)
        XCTAssertTrue(restored.setTitleRule(a, " "))
        XCTAssertEqual(restored.group(of: otherEditor, title: "IDEA - project"), b)
    }

    func testDeletingRuleGroupUngroupsCurrentWindowsWithoutBreakingOtherRules() throws {
        var catalogue = WindowGroupCatalogue()
        let a = try XCTUnwrap(catalogue.add("Project"))
        let b = try XCTUnwrap(catalogue.add("IDEA"))
        XCTAssertTrue(catalogue.setTitleRule(a, "project"))
        XCTAssertTrue(catalogue.setTitleRule(b, "idea"))
        XCTAssertTrue(catalogue.remove(a, returningMembers: [editor]))
        XCTAssertNil(catalogue.group(of: editor, title: "IDEA - project"))
        XCTAssertEqual(catalogue.group(of: otherEditor, title: "IDEA - project"), b)
    }

    func testScopesSeparateWindowsInTheSameApplication() throws {
        var catalogue = WindowGroupCatalogue()
        let development = try XCTUnwrap(catalogue.add("Development"))
        let communication = try XCTUnwrap(catalogue.add("Communication"))
        catalogue.assign(editor, to: development)
        catalogue.assign(otherEditor, to: communication)
        XCTAssertTrue(catalogue.allows(editor, in: .group(development)))
        XCTAssertFalse(catalogue.allows(otherEditor, in: .group(development)))
        XCTAssertTrue(catalogue.allows(otherEditor, in: .all))
        XCTAssertFalse(catalogue.allows(editor, in: .ungrouped))
        XCTAssertTrue(catalogue.allows(nil, in: .ungrouped))
        catalogue.assign(editor, to: nil)
        XCTAssertTrue(catalogue.allows(editor, in: .ungrouped))
    }

    func testNamesAndMissingGroupsAreValidated() throws {
        var catalogue = WindowGroupCatalogue()
        let development = try XCTUnwrap(catalogue.add(" Development "))
        let communication = try XCTUnwrap(catalogue.add("Communication"))
        XCTAssertNil(catalogue.add("development"))
        XCTAssertNil(catalogue.add("  "))
        XCTAssertFalse(catalogue.rename(communication, to: "Development"))
        XCTAssertTrue(catalogue.rename(development, to: "Projects"))
        XCTAssertEqual(catalogue.groups.first?.name, "Projects")
        catalogue.select(.group(development))
        catalogue.select(.group(UUID()))
        XCTAssertEqual(catalogue.scope, .group(development))
    }

    func testDeletingSelectedGroupUngroupsItsWindowsAndPersistsTheResetScope() throws {
        var catalogue = WindowGroupCatalogue()
        let projects = try XCTUnwrap(catalogue.add("Projects"))
        let communication = try XCTUnwrap(catalogue.add("Communication"))
        catalogue.assign(editor, to: projects)
        catalogue.assign(otherEditor, to: communication)
        catalogue.select(.group(projects))
        XCTAssertTrue(catalogue.remove(projects))
        XCTAssertFalse(catalogue.remove(projects))
        let stored = try JSONEncoder().encode(catalogue)
        let restored = try JSONDecoder().decode(WindowGroupCatalogue.self, from: stored)
        XCTAssertEqual(restored.groups.map(\.id), [communication])
        XCTAssertEqual(restored.scope, .ungrouped)
        XCTAssertTrue(restored.allows(editor, in: .ungrouped))
        XCTAssertEqual(restored.group(of: otherEditor), communication)
    }

    func testAssignmentsRoundTripWithoutFollowingAReusedProcess() throws {
        var catalogue = WindowGroupCatalogue()
        let group = try XCTUnwrap(catalogue.add("Projects"))
        catalogue.select(.group(group))
        catalogue.assign(editor, to: group)
        let stored = try JSONEncoder().encode(catalogue)
        let restored = try JSONDecoder().decode(WindowGroupCatalogue.self, from: stored)
        XCTAssertEqual(restored.scope, .group(group))
        XCTAssertEqual(restored.group(of: editor), group)
        let relaunched = WindowGroupMember(windowId: 10, processId: 42, processLaunchTime: 101)
        XCTAssertNil(restored.group(of: relaunched))
    }
}
