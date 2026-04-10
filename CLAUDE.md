# CLAUDE.md

Guidance for Claude (and other AI assistants) working in this repository.

## Repository Overview

**Productivity** is a monorepo for personal productivity software. It currently
contains a single product:

- **Jeeves** — a unified task manager for macOS and iOS that aggregates tasks
  from Apple Reminders and Microsoft To Do into one Things 3-inspired interface,
  and exposes them via an ICS calendar feed for tools like Outlook.

The repository may grow to host additional productivity tools over time;
isolate new products in their own top-level directory (mirroring `Jeeves/`).

## Project: Jeeves

### Tech Stack

- **Language:** Swift 5.9+
- **UI:** SwiftUI (single shared codebase, multi-platform)
- **Platforms:** macOS 14+, iOS 17+
- **Concurrency:** Swift `async/await`, `@MainActor` for UI-bound stores
- **Persistence:** Local JSON files in `Application Support/Jeeves/`
- **Apple Reminders integration:** EventKit
- **Microsoft To Do integration:** Microsoft Graph API + OAuth via
  `ASWebAuthenticationSession`
- **Calendar export:** A small `Network.framework` HTTP server (`CalendarServer`)
  that serves an `ICSExporter`-generated `.ics` feed on `localhost:8042`.

### Build Systems

Jeeves has **two** parallel build configurations — keep both in sync when you
add, rename, move, or delete source files:

1. **Xcode project (primary):** `Jeeves/Jeeves.xcodeproj/project.pbxproj`
   - Targets: `Jeeves-macOS`, `Jeeves-iOS`
   - Build via Xcode or `xcodebuild -project Jeeves/Jeeves.xcodeproj -scheme Jeeves-macOS`
2. **Swift Package Manager (alternative):** `Jeeves/Package.swift`
   - Library product: `JeevesCore`
   - Source list under `targets[0].sources` is **explicit**, not glob-based —
     any new `.swift` file must be added there.

When adding files, update **both** `project.pbxproj` (PBXBuildFile + PBXFileReference
sections + the appropriate Sources build phase for each target) **and**
`Package.swift`.

### Directory Layout

```
Jeeves/
├── Jeeves.xcodeproj/project.pbxproj    # Xcode build definition (both targets)
├── Package.swift                        # SwiftPM alternative
├── Shared/                              # All cross-platform Swift sources
│   ├── JeevesApp.swift                  # @main App; defines keyboard shortcuts
│   ├── Models/
│   │   └── UnifiedTask.swift            # Core types: UnifiedTask, Project,
│   │                                    # Area, Heading, Tag, ChecklistItem,
│   │                                    # TaskSchedule, TaskPriority,
│   │                                    # TaskSource, SidebarItem
│   ├── Services/
│   │   ├── TaskStore.swift              # @MainActor ObservableObject; JSON
│   │   │                                # persistence + CRUD + filtered views
│   │   ├── SyncEngine.swift             # Orchestrates 2-way sync, auto-sync
│   │   ├── AppleRemindersService.swift  # EventKit wrapper
│   │   └── MicrosoftToDoService.swift   # Graph API + OAuth wrapper
│   ├── CalendarExport/
│   │   ├── ICSExporter.swift            # Tasks → iCalendar (VTODO/VEVENT)
│   │   └── CalendarServer.swift         # Local HTTP server on :8042
│   ├── Extensions/
│   │   ├── Color+Theme.swift            # Things 3-inspired palette
│   │   └── Date+Helpers.swift
│   ├── Views/
│   │   ├── ContentView.swift            # NavigationSplitView root
│   │   ├── Components/                  # TaskRowView, TaskDetailView,
│   │   │                                # SidebarView, QuickAddView
│   │   └── Screens/                     # TaskListScreen, ProjectScreen,
│   │                                    # SettingsScreen
│   └── Assets.xcassets/
├── iOS/
│   ├── Info.plist                       # NSRemindersUsageDescription, URL types
│   └── Jeeves.entitlements
└── macOS/
    ├── Info.plist
    └── Jeeves.entitlements              # Sandbox + network client/server +
                                         # calendars + user-selected files
```

### Architecture & Data Flow

```
   ┌──────────────────┐    ┌───────────────────────┐
   │ Apple Reminders  │    │ Microsoft To Do       │
   │ (EventKit)       │    │ (Graph API + OAuth)   │
   └────────┬─────────┘    └───────────┬───────────┘
            │ fetchTasks / updateTask  │
            ▼                          ▼
       ┌─────────────────────────────────────┐
       │           SyncEngine                │  ← @MainActor
       │  syncAll(), pushLocalChanges(),     │     auto-sync timer
       │  startAutoSync(interval: 300)       │     (5 min default)
       └────────────────┬────────────────────┘
                        │ mergeTasks()
                        ▼
       ┌─────────────────────────────────────┐
       │           TaskStore                 │  ← @MainActor ObservableObject
       │  @Published tasks/projects/areas/   │     JSON persistence
       │  tags + CRUD + filtered views       │     under Application Support/
       └────────────────┬────────────────────┘
                        │
        ┌───────────────┼─────────────────┐
        ▼               ▼                 ▼
   ContentView    CalendarServer    SwiftUI Views
   (Navigation     → ICSExporter    (TaskListScreen,
    Split View)    → http://         ProjectScreen,
                   localhost:8042/   SidebarView, ...)
                   jeeves-tasks.ics
```

Key invariants:

- **`TaskStore` is the single source of truth.** All views observe it; all
  external sources merge into it. Never bypass the store to mutate task state
  from a view.
- **`@MainActor`** is applied to `TaskStore`, `SyncEngine`, and `CalendarServer`.
  Anything that touches their state from a background task must hop back to the
  main actor (`Task { @MainActor in ... }`).
- **Merging** (`TaskStore.mergeTasks`) matches on `(sourceID, source)` tuple to
  avoid duplicates and **preserves local-only fields** (`schedule`, `projectID`,
  `areaID`, `headingID`, `tags`, `sortOrder`). Honor that when extending merge
  logic — local organization should never be clobbered by an external sync.
- **`UnifiedTask`** is the canonical model. Source-specific data (EKReminder,
  GraphTask) is converted at the service boundary, not exposed to views.
- **Persistence** is naive `JSONEncoder`/`JSONDecoder` on full collections.
  `TaskStore.save()` rewrites every JSON file on every mutation; this is fine
  at current scale, but be aware before introducing very large datasets.

### Key Conventions

#### Swift / SwiftUI

- **Concurrency:** Prefer `async`/`await`. Long-running work happens in
  `Task { ... }`, results land back on `@MainActor`.
- **Optionals at boundaries:** Network/EventKit calls use `try?` liberally and
  swallow errors with `print("[Component] ...")` logging. When adding new
  failure modes, surface them via `@Published` error properties (see
  `SyncEngine.syncError`) rather than fatal errors.
- **`#if canImport(EventKit)` / `#if os(macOS)`** guards are used so the same
  source compiles for iOS and macOS, and so SwiftPM builds work even where the
  framework isn't present. Use the same pattern for any new
  platform-conditional code.
- **Notification-based shortcuts:** Keyboard shortcuts in `JeevesApp.swift`
  post `Notification.Name`s defined at the bottom of that file
  (`.newTaskShortcut`, `.quickAddShortcut`, `.syncAllShortcut`). Views observe
  them via `NotificationCenter`.
- **No third-party dependencies.** Stick to Apple frameworks unless there's a
  compelling reason — the SwiftPM target currently has none.

#### Models

- New persisted fields on `UnifiedTask`/`Project`/`Area`/`Tag` must be
  optional or have a default value (the JSON store has no migration layer).
- Enums that are persisted (`TaskSource`, `TaskPriority`, `TaskSchedule`,
  `RecurrenceRule.Frequency`) use stable raw values — don't renumber/rename.
- `TaskSchedule` is a `Codable` enum with associated values. When adding cases,
  also update:
  - `TaskStore`'s filtered-view helpers (`isScheduleInbox`, etc.)
  - `SidebarItem` if it represents a new top-level list
  - `Color+Theme.swift` `sidebarColor(for:)` mapping

#### Views

- **Three-pane layout:** `ContentView` is a `NavigationSplitView` of
  sidebar / content / detail. New top-level lists slot in via `SidebarItem`
  and a branch in `ContentView.contentView`.
- **Theme colors** live in `Extensions/Color+Theme.swift`. Use semantic names
  (`.textPrimary`, `.cardBackground`, `.sidebarInbox`, etc.) rather than raw
  `Color(red:green:blue:)`.
- Screen-level views go under `Views/Screens/`; reusable pieces go under
  `Views/Components/`.

### Configuration & Secrets

- `MicrosoftToDoService.Configuration.default` ships with the placeholder
  `clientID = "YOUR_CLIENT_ID"`. Real OAuth requires registering an Azure AD
  app and supplying the actual client ID and redirect URI
  (`msauth.com.jeeves.app://auth`, also declared in `iOS/Info.plist`'s
  `CFBundleURLTypes`).
- macOS entitlements (`Jeeves/macOS/Jeeves.entitlements`) require:
  - App Sandbox
  - `network.client` (Graph API + OAuth)
  - `network.server` (CalendarServer on :8042)
  - `personal-information.calendars` (EventKit / Reminders)
- iOS requires `NSRemindersUsageDescription` in `Info.plist`.

### Build, Run, Test

This repo currently has **no test target and no CI configuration**. There are
no `.xctestplan` files, no test sources, and no GitHub Actions workflows. If
you're asked to add tests, create a new SwiftPM test target or an Xcode test
target and wire it into both build systems.

Common manual workflows:

- **Open in Xcode:** `open Jeeves/Jeeves.xcodeproj`
- **Build macOS via CLI:**
  `xcodebuild -project Jeeves/Jeeves.xcodeproj -scheme Jeeves-macOS build`
- **Build via SwiftPM (library only):** `cd Jeeves && swift build`
  - Note: SwiftPM builds `JeevesCore` as a library, not a runnable app, and
    does not ship resources. Use it for headless type-checking; use Xcode for
    actually running the app.

## Working in This Repository

### Git Workflow

- Default branch: `main`
- Active feature branches use the form `claude/<short-description>-<id>`
- Always develop on the branch you were assigned. Do not push to `main`.
- Use `git push -u origin <branch>` for new branches.
- **Do not create PRs unless explicitly asked.**

### When You Make Changes

1. **Adding a Swift file:**
   - Place it under `Jeeves/Shared/...` in the right subdirectory.
   - Add it to `Jeeves/Package.swift` (`sources` array).
   - Add `PBXBuildFile` + `PBXFileReference` entries in
     `Jeeves/Jeeves.xcodeproj/project.pbxproj`, and add the file to **both**
     the macOS and iOS Sources build phases (the project uses paired `A1xxxx`
     and `A2xxxx` build-file IDs — follow the existing numbering pattern).

2. **Renaming/moving a Swift file:** mirror the change in `Package.swift` and
   `project.pbxproj` (`path = ...` and any group references).

3. **Adding a persisted field:** make it optional or default-valued; do **not**
   write a migration — the JSON store reads with `try?` and silently falls
   back to defaults on decode failure, which is acceptable for now but means
   bad changes silently wipe data. Tread carefully.

4. **Touching sync logic:** preserve the local-only field allow-list in
   `TaskStore.mergeTasks` and the `(sourceID, source)` matching key.

5. **UI changes:** prefer the existing semantic colors and spacing patterns;
   the design intent is "Things 3 on Apple platforms."

### Things to Avoid

- Don't add third-party SwiftPM dependencies without a strong reason.
- Don't introduce force-unwraps in service code paths that touch the network
  or EventKit — they can fail at runtime in user environments.
- Don't bypass `TaskStore` to write directly to the JSON files or to mutate
  `@Published` arrays from outside `@MainActor`.
- Don't commit real OAuth client IDs or tokens. The placeholder
  `"YOUR_CLIENT_ID"` should remain in source; real values belong in a local
  config that is never committed.
- Don't create `*.md` documentation files unless explicitly asked. (This
  `CLAUDE.md` is the exception, since it's the assistant guide.)
