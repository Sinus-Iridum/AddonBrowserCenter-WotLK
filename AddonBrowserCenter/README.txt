Addon Browser Center
Version 1.16.000
Target: World of Warcraft 3.3.5a / Interface 30300
Author: Sinus_Iridum

WHAT THIS ADDON IS
------------------
Addon Browser Center is a standalone in-game addon browser and manager. It uses its own frames and
its own internal management code. It does not require Ace3, LibStub, SharedMedia, or another addon.
It does not register itself inside Blizzard's Interface Options panel.

OPENING THE ADDON
-----------------
/abc
/abc settings
/abc modules
/addonbrowsercenter

A launcher button is also added to the ESC/Game Menu.


SETTINGS 1.0 / GAME MENU LAUNCHER 2.0
----------------------------------------
Advanced -> Settings is the canonical home for startup behavior, launcher placement, common appearance/behavior controls and safe reset shortcuts.

Basic and Advanced modes remember their last selected tabs independently. Each mode can open to Last selected tab or a specific tab. If the configured startup tab belongs to an Unloaded module, ABC falls back to Addons; Disabled modules still open their disabled-state page.

The ESC/Game Menu launcher can be shown or hidden and placed Inside, Above, Below, Left or Right of the Blizzard menu. Inside/Above/Below use the full Addon Browser Center label. Left/Right default to a compact ABC side tab, with optional Addon Browser or full-name labels. X/Y fine offsets and Reset Launcher are included.

Settings also provides direct controls for theme, Filter Match All/Any, dependent-disable policy, window/column reset, Clear Filters, Reset Presence History and Modules.

MODULES 1.0
-----------
Advanced -> Modules controls optional workspaces with three states:
- Loaded: active now.
- Disabled: code remains available but module-specific refreshes/polling/work are inactive; re-enable immediately without reloading.
- Unloaded: not initialized for this session. Crossing into or out of Unloaded requires /reload. The tab stays visible but greyed out and explains the reload requirement in its tooltip.

Fresh installs use the lighter recommended setup: Profiles, Folders and Dependencies Loaded; Load Metadata and Diagnostics Disabled; Import, Performance and Troubleshooting Unloaded. Existing installations upgraded from v1.14 keep all old tabs Loaded so an update never unexpectedly removes functionality. Use Recommended Defaults in Modules if you want the leaner setup.

Folder Date Export is Core and remains available from the Modules page even when Diagnostics is inactive. Addons, Settings, Modules, About, dependency-disable safety, and presence/history storage are Core.

FILTER COMBINATIONS 2.0
-----------------------
The Addons Filter menu supports multiple active filters. Choose Match All to require every selected filter or Match Any to accept any selected filter. Clicking an active filter again removes only that filter; the menu stays open and refreshes its checkmarks while you edit the combination. Clear All remains available when you actually want to reset the whole stack. Right-click Filter still cycles one single filter. Folder selection remains independent, so state/history filters can be combined with a virtual folder, search text, sort order and grouping. Existing pre-v1.13 single-filter settings migrate into a one-item filter stack.

DEPENDENCIES 2.0
----------------
Advanced -> Dependencies now provides an expandable relationship tree for required dependencies, optional dependencies, and addons that recursively require the selected addon. Expand or collapse branches individually, or use Expand All / Collapse All. Missing dependencies and enabled/loaded state are shown inline.

Dependent Disable Policy controls what happens when disabling something still needed by enabled addons:
- Warn + Ask: safe default; explain recursive impact and require explicit confirmation.
- Include Dependents: automatically add enabled recursive dependents to the pending disable batch.
- Block: refuse the disable while enabled dependents remain.

Folder disable and Disable Profile Addons use the same policy. Disable All also preserves required dependencies of protected addons.

CURRENT ADVANCED TOOLSET
------------------------
Advanced mode includes Profiles, Import, Folders, Dependencies, Load Metadata, Performance, Troubleshooting, Diagnostics, Settings, Modules and About. The Addons explorer includes persistent Explorer-style columns/order/widths, natural sorting, history/presence filters, private informational tooltips, responsive resize handling and multi-selection. Diagnostics also exposes Folder Date Export in Raw Data, Windows PowerShell and Linux Shell modes.

BASIC / ADVANCED
----------------
Basic mode keeps normal addon management easy to reach.
Advanced mode exposes deeper tools such as Profiles/Import migration, virtual Folders, the Dependency Inspector, detailed
metadata, a dedicated Performance profiler, Troubleshooting, Diagnostics, Settings, Modules, and About. Both modes use the same underlying addon state.

MIGRATION / IMPORT
------------------
Advanced -> Import can migrate persisted addon sets from supported addon managers into Addon Browser Center profiles.

v1.07.000 supports ACP first. Addon Browser Center reads ACP_Data.AddonSet and never modifies ACP_Data. You can:
- preview/select individual ACP sets before import;
- import to Account or Character profile scope;
- keep both, skip, or explicitly replace conflicting profile names;
- preserve currently missing addon names inside imported profiles;
- optionally import ACP protected-addon choices.

WoW does not let one addon read another addon's SavedVariables file directly. If ACP is installed but ACP_Data is not loaded, the Import page can enable ACP and reload once. After import, ACP can be disabled again if desired.

ACP's runtime Default set is not persisted in ACP_Data and therefore cannot be recovered as a named saved set. Persisted numeric/class/custom ACP sets are importable.

PENDING CHANGES
---------------
Addon Browser Center no longer uses the word "stage" in the user interface.

Checking, enabling, disabling, or applying a profile creates PENDING CHANGES. Nothing is committed
by Addon Browser Center until you press Apply or Apply + Reload. Revert discards those pending
changes and returns to the last applied state.

MULTI-SELECTION
---------------
Left-click: select one addon
Ctrl + left-click: add/remove one addon from selection
Shift + left-click: select a range
Ctrl + Shift + left-click: add a range
Right-click: open actions for the current selection

Selection and enable-state checkboxes are deliberately separate concepts.

FILTER / SORT / GROUP / FOLDERS CONTROLS
-----------------------------------------
Filter, Sort, Group, and Folders are direct-choice controls:
- Left-click: open a dropdown and choose directly.
- Right-click: cycle to the next option.

Folders has its own selector after Group; folder membership is no longer mixed into the main Filter menu.
Sort direction is chosen inside the Sort dropdown.

EXPLORER-STYLE COLUMNS
----------------------
The Addons list uses clickable column headers similar to a file manager. Available columns are State,
Addon, Author, Version, Folder, First Seen, Memory, CPU, and Status. Memory and CPU are optional by
default and can be enabled from the same right-click column chooser.

- Left-click a header to sort by it; click again to reverse the order.
- Right-click ANY header to choose which columns are visible.
- Column choices are saved. You can keep only the columns you care about (for example Addon + First Seen).
- At least one column must remain enabled.
- If the window becomes too narrow for all enabled columns, lower-priority columns are temporarily
  auto-hidden without changing your saved choices. They return when there is room again.

The column layout measures the actual list pane, including the smaller Advanced-mode list beside the
inspector, so headers and row text stay inside the list instead of drawing over the inspector.

FIRST-SEEN HISTORY / "OLDEST TO NEWEST"
---------------------------------------
WoW 3.3.5a does NOT expose filesystem creation dates, install dates, ZIP timestamps, or folder
modification times to addons. A .toc file also does not contain a reliable installation timestamp.

Starting with 1.03.000, Addon Browser Center therefore keeps its own first-seen history in
SavedVariables. It records when each addon folder is FIRST SEEN BY ADDON BROWSER CENTER and whether
an addon previously known to Addon Browser Center is currently absent.

The Sort menu includes "First Seen by Addon Browser Center" and can be ordered Oldest first or Newest first.
Important: every addon already installed when 1.03.000 first runs becomes part of the same baseline
scan. The sort becomes genuinely useful over time as addons are added later.

VIRTUAL FOLDERS
---------------
Advanced mode includes Folders. These are organizational folders stored inside Addon Browser Center.
They DO NOT move, rename, create, or delete folders inside Interface\\AddOns.

You can:
- create / rename / delete virtual folders
- select multiple addons and add/remove them from a folder
- search by virtual folder name
- select a virtual folder from the dedicated Folders dropdown
- select No Folder from that same dropdown
- group by virtual folder
- sort by virtual folder

If an addon is later removed from Interface\\AddOns, its virtual-folder membership remains remembered
so the folder can report it as missing/removed.

DEPENDENCY INSPECTOR
--------------------
Advanced mode now has a Dependencies tab. It shows:
- required dependencies
- recursive dependency tree
- missing required dependencies
- optional dependencies when the client exposes them
- addons that directly require the selected addon

It can enable required dependencies or select recursive requirements / recursive dependents for
bulk work in the Addons tab.

CURRENT CORE FEATURES
---------------------
- standalone movable/resizable window
- /abc + /addonbrowsercenter
- ESC/Game Menu launcher
- Basic / Advanced modes
- 10 themes (5 Classic, 5 Modern; each family has 3 dark + 2 light) chosen from an organized dropdown
- search by title, addon folder, author, notes, metadata, and virtual folders
- dropdown Filter / Sort / Group / Folders with right-click cycling
- clickable Explorer-style list columns with Author / Version / Folder / First Seen / Status when space allows
- enable / disable / Enable All / Disable All / Revert / Apply / Apply + Reload
- Windows-style multi-selection and bulk context actions
- protected addons; Addon Browser Center protects itself
- recursive required-dependency enabling
- missing dependency and reverse-dependent information
- Load-on-Demand status and Load Now
- account and character profiles
- duplicate profiles, copy between account/character scope, and compare profile differences
- profile replace/add/disable behavior through pending changes
- virtual folders
- first-seen history beginning with 1.03.000
- confirmed Reset First-Seen Dates and full Reset Database tools in Diagnostics
- dedicated Advanced Performance tab with loaded-addon memory totals, shares and sortable columns
- explicit opt-in WoW CPU profiling controls with warning + required reload
- local CPU sample reset, CPU ms/s and relative CPU-share display when profiling is enabled
- opt-in 2-second live refresh that only runs while the Performance tab is visible
- optional Memory / CPU columns in the main Addons list
- diagnostics summary

PERFORMANCE / CPU PROFILING
---------------------------
Advanced mode includes a dedicated Performance tab. It measures loaded addons using WoW's own
memory/CPU APIs. Memory data can be refreshed without enabling CPU profiling.

CPU profiling is intentionally OFF by default because WoW's scriptProfile mode adds overhead.
Addon Browser Center only changes it after an explicit confirmation and then reloads the UI, matching
the old client requirement. Disable it again when troubleshooting is finished.

The CPU table reports a LOCAL Addon Browser Center sample in milliseconds per second (ms/s). Reset CPU
Sample starts a new local baseline without globally resetting another addon's profiling measurements.
CPU % is relative to the total measured addon CPU rate, so use it as a comparison aid rather than an
absolute diagnosis.

Live refresh is optional. When enabled it refreshes approximately every 2 seconds, only while the
Performance tab is visible; leaving the tab or closing the window removes the OnUpdate handler.

TROUBLESHOOTING / FAULT FINDER
------------------------------
Advanced mode includes a guided troubleshooting wizard inspired by the useful fault-finding workflow found in
Simple Addon Manager. It snapshots the currently enabled addon state, excludes protected addons and
Addon Browser Center itself, disables roughly half of the candidate set, then reloads. After each reload
it asks whether the original problem still happens and narrows the candidate set based on the answer.

Candidate sources include all enabled addons, the current multi-selection, the current search/view, the
selected virtual folder, or the selected profile. Sessions survive reloads and automatically reopen the
Troubleshooting tab. Restore Original returns to the pre-test addon setup; when one suspect remains,
Keep Suspect Disabled restores everything else and leaves only that suspect disabled.

The wizard is designed for single-addon faults. Problems that require two addons interacting can need
additional manual verification, so the UI says this explicitly.

THEME MENU AND LIGHT-THEME REVISION
-----------------------------------
The title-bar theme control is now a direct dropdown rather than a theme cycler. Themes are grouped as
Classic Dark, Classic Light, Modern Dark, and Modern Light. All four light themes were rebalanced with
stronger panel separation, darker outer backgrounds, clearer borders, and higher-contrast rows/text.

TITAN PANEL (OPTIONAL)
----------------------
If Titan Panel is installed, Addon Browser Center registers an optional icon launcher using
Interface\Icons\INV_Gizmo_02. Left-clicking the Titan icon opens/closes Addon Browser Center. Titan is
not required; the integration is skipped when Titan Panel is absent.

ABOUT TAB
---------
Advanced mode includes an About tab after Diagnostics with version/client information, author/maintainer,
standalone-library policy, slash commands, optional Titan detection, and reference-project credits.

PERFORMANCE PRINCIPLES
----------------------
- reusable addon row pool instead of a permanent frame per installed addon
- cached metadata
- no permanent background OnUpdate loop
- metadata work occurs mainly when the window opens or the user explicitly refreshes
- CPU profiling is never enabled silently; the user must explicitly confirm it and reload
- live performance refresh is opt-in and its OnUpdate exists only while the visible Performance tab needs it

This remains an actively developed project. In-game testing on an actual 3.3.5a client is the final
authority for UI behavior and compatibility.


MIGRATION ROADMAP
-----------------
A later migration assistant is planned for users moving from ACP and other compatible addon managers.
It will only import data when the source addon and a known SavedVariables layout are detected, will
preview what can be imported, and will never silently overwrite Addon Browser Center profiles.
