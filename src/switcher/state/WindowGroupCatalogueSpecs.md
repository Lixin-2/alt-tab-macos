# Window groups

Settings → Manage Window Groups selects Normal Mode or Group Mode and manages names. Normal Mode keeps AltTab’s standard card cycling and has no group tabs. Group Mode reopens at its last scope. The first summon opens the switcher; repeating the summon or reverse switch shortcut cycles through Ungrouped Windows and custom groups in tab order. Legacy All Windows selections open in Ungrouped Windows.

The group tabs sit above the cards. The grouped switcher initially highlights the first visible card, never an out-of-group or hidden window. Clicking a tab changes the scope and keeps the switcher open without activating a window, even when the pointer transaction includes the release of the summon modifier. Tabs stay available for empty groups; the active tab scrolls into view when the selection or strip layout changes.

The trailing + and − buttons stay visible while the tabs scroll. + names and opens a new empty group. − confirms deletion of the active custom group and is disabled in Ungrouped Windows. The switcher dismisses while the dialog owns input, then reopens with the same shortcut configuration without activating a card. Cancel leaves the existing scope and group membership unchanged.

Previous Card and Next Card in Group default to `[` and `]`. They use the existing shortcut recorder, work only while the grouped switcher is visible, and cycle through eligible cards without changing tabs. During search editing, unmodified printable keys still go to the field. A new default must not override an existing conflicting shortcut.

Assign, remove, or move a window to a new group through its tile’s context menu. A window belongs to one group. Group filtering combines with shortcut filters and search. For one-window-per-app shortcuts, the representative comes from the eligible windows in the current group.

Deleting a group returns its windows to Ungrouped Windows and resets the selected scope if it was that group. Names and assignments are saved locally. The window ID, owning process ID and process launch time restore assignments to windows still open when AltTab restarts, not to windows from a relaunched app.
