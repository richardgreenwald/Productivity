# Assignment Desk — Setup and Operation

The Assignment Desk is a Jeeves sidebar module that calls Claude on a weekly
schedule (default: **Fridays at 9 am local time**) to research current news
across your beats and deliver five pitch-ready story ideas. Each pitch includes
a news peg, a historical zoom-out, publication probabilities, a drafted email
pitch, and 15–20 sourced links.

## Files added

```
Jeeves/Shared/AssignmentDesk/
  Models/
    Pitch.swift
    PitchSet.swift
    Beat.swift
    AssignmentDeskSettings.swift
  Services/
    AssignmentDeskPrompt.swift       ← system & user prompts (voice lives here)
    KeychainService.swift            ← Anthropic API key storage
    PitchStore.swift                 ← JSON persistence in Application Support
    ClaudeClient.swift               ← Anthropic Messages API + web_search + tool use
    AssignmentDeskScheduler.swift    ← weekly timer + catch-up logic
    AssignmentDeskNotifier.swift     ← macOS user notifications
    AssignmentDeskCoordinator.swift  ← glue
  Views/
    AssignmentDeskScreen.swift
    PitchCardView.swift
    AssignmentDeskSettingsSheet.swift
    AssignmentDeskOnboardingView.swift
```

Four existing Jeeves files were edited to wire the module into the sidebar:

- `Shared/Models/UnifiedTask.swift` — added `SidebarItem.assignmentDesk`.
- `Shared/Extensions/Color+Theme.swift` — added sidebar accent color.
- `Shared/Views/Components/SidebarView.swift` — added a **WRITING** section
  containing the Assignment Desk row (with unread-count badge).
- `Shared/Views/ContentView.swift` — routes `.assignmentDesk` selection to
  `AssignmentDeskScreen`, owns the coordinator, and starts the scheduler on
  first appearance.

The `Package.swift` manifest has been updated to include the new files.

## Building in Xcode

The `Jeeves.xcodeproj` project is the canonical build target. After pulling
this branch:

1. Open `Jeeves/Jeeves.xcodeproj` in Xcode.
2. In the Project Navigator, right-click the `Shared` group and choose
   **Add Files to "Jeeves"…**. Select the new `AssignmentDesk/` directory,
   tick **Create groups** (not folder references), and add it to both the
   `Jeeves (macOS)` and `Jeeves (iOS)` targets.
3. Verify **Signing & Capabilities** on the macOS target:
   - *App Sandbox* on.
   - *Outgoing Connections (Client)* on (already set for Microsoft ToDo sync).
   - *User Notifications* doesn't require a capability toggle on macOS 11+,
     but if the app is sandboxed and you plan to distribute through the App
     Store, add the *Push Notifications* capability and a valid
     `UNNotificationServiceExtension` manifest entry.
4. Build and run the macOS target (⌘R).

You will see a new **WRITING → Assignment Desk** item in the sidebar. Click it
and the onboarding wizard will prompt for your Anthropic API key.

## API key

Get a key at https://console.anthropic.com/settings/keys. Paste it into the
onboarding screen (or Settings sheet later). Keys are stored in the macOS
Keychain under service `com.jeeves.assignmentdesk`, account
`anthropic-api-key`, with `kSecAttrAccessibleAfterFirstUnlock`. Remove via the
Settings sheet at any time.

## Cost

Rough per-run estimates at current Anthropic pricing (April 2026):

| Model    | Input cache hit | Typical run cost  | Monthly (4 runs)  |
|----------|-----------------|-------------------|-------------------|
| Opus 4.7 | ~$0.15          | $2.50 – $4.00     | $10 – $16         |
| Sonnet 4.6 | ~$0.05        | $0.80 – $1.50     | $3.20 – $6.00     |
| Haiku 4.5  | ~$0.02        | $0.25 – $0.50     | $1 – $2           |

The heavy cost driver is the number of `web_search` calls the model makes.
The system prompt uses `cache_control: ephemeral` so the ~2 kB brief is
re-used at cache-hit rates across weekly runs.

## Scheduling

The scheduler is an in-process `Timer` on `AssignmentDeskScheduler`. On every
app launch it:

1. Checks whether the **previous** scheduled slot (within the last 8 days) has
   passed AND no run has happened since; if so, fires immediately ("catch up").
2. Computes the next firing date from your schedule and arms a timer.

This means the app needs to be running on the scheduled day to fire *on time*,
but will always catch up on next launch. If you prefer firing while the Mac is
asleep, two paths: (a) add a `launchd` agent that opens Jeeves at 9 am Friday,
or (b) add a helper XPC daemon with `NSBackgroundActivityScheduler` — neither
is included in this module.

## Editing voice and beats

The agent's voice and beats are editable at runtime via **Settings** (gear icon
top-right of the Assignment Desk pane). The voice field is a free-form text
block; edit it whenever your style shifts.

If you want a structural change to the prompt shape (e.g. different schema for
pitches), edit `AssignmentDesk/Services/AssignmentDeskPrompt.swift` and the
matching `submit_pitches` JSON schema in `ClaudeClient.swift`.

## Local data layout

Pitch history lives at:

```
~/Library/Application Support/Jeeves/AssignmentDesk/
  pitch-sets.json
  settings.json
```

The API key is in the Keychain, not on disk.

## Known caveats

- **Web search tool version**: the code pins `web_search_20250305`. If
  Anthropic ships a newer version, bump `webSearchToolVersion` on
  `ClaudeClient`.
- **Long-running runs**: typical research runs are 60–180 seconds. The
  URLSession timeout is 600 s.
- **iOS**: the screen compiles for iOS but is not optimized — the history
  rail is a fixed 260 pt width that's cramped on iPhone. Treat it as macOS-
  first for now.
- **No background execution**: a weekly run fires only while Jeeves is
  running or at next launch (see Scheduling above).
