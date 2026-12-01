# Yapi v2 notes

Branch `yapi-v2`. Written on a Linux box without Xcode, so **nothing here has
been compiled against the macOS SDK yet**. Pure-Foundation logic was compiled
and run with Swift 6.1.2 on Linux (`LogicChecks/run.sh`, all checks pass).
Every Swift file passes `swiftc -parse` (syntax only).

## Fixed: things that would not have compiled or worked in v1

| v1 problem | v2 fix |
|---|---|
| SwiftData model named `Task` shadowed Swift Concurrency `Task`, so every `Task { … }` was a compile error | Model renamed to `TaskItem` |
| `AVAudioSession` used in `SpeechService` (iOS-only API) | Removed; macOS uses `AVAudioEngine` directly |
| `hourPattern.maxElement(by:)` (no such method) | Insights rewritten (`UsageInsightsEngine`) |
| `project.pbxproj` reused object id `1A000001` for both a build file and the app product, shared one config list between project and target, never referenced the asset catalog | Rewritten as an Xcode 16 synchronized-folder project (objectVersion 77); Info.plist/entitlements/docs excluded from resources |
| Hotkey callback read `AppDelegate` with `assumingMemoryBound(...).pointee` (undefined behaviour) | `Unmanaged.fromOpaque(...).takeUnretainedValue()`, hotkey ref kept and unregistered |
| Capture panel had no `modelContainer`, so saved tasks went nowhere | One shared `ModelStore.shared` container for every scene and the AppKit panel |
| Default folders were never seeded; static `@Model` instances were reused | `seedDefaultFolders` on first launch, `Folder.makeDefaults()` makes fresh objects |
| Journal/Focus/Insights views were never reachable | New `MainView` sidebar: Today, Focus, Journal, Patterns |
| Return card vanished instantly (`markAppOpened` recomputed the gap on appear) | Gap measured once at launch |
| Journal audio saved to the temp folder (wiped), recorded with two mic clients at once | One `AVAudioEngine` tap feeds speech **and** writes the `.m4a` into Application Support |
| `.defaultCritical` sound / `.timeSensitive` notifications need special entitlements | `.default` / `.active` |
| `NSApp.sendAction(showSettingsWindow:)` doesn't work on macOS 14 | `SettingsLink` |
| Red used for Relationships folder and the recording dot | Soft rose and calm violet; no red anywhere |
| Our `TimelineView` struct would have shadowed SwiftUI's `TimelineView` | Renamed to `DayTimelineView` |
| Many-to-many people relationship had no inverse | Inverses on `Person.tasks` and `TaskItem.focusSessions` |

## Now actually implemented

1. **On-device parser (Apple Foundation Models)** – `OnDeviceLLMParser.swift`
   - Real code, no longer commented out: `SystemLanguageModel.default.availability`,
     `LanguageModelSession(instructions:)`, `respond(to:generating:options:)` with a
     `@Generable YapiTaskDraft` (title, folder enum, people, estimatedMinutes,
     dayOffset, hour, minute) and `@Guide` ranges. Prewarm, 8 s timeout,
     `GenerationError` handled.
   - Guarded by `#if canImport(FoundationModels)` + `@available(macOS 26.0, *)`.
   - `ParseMerger` (tested on Linux): rules win for explicit dates and stated
     durations; model wins for title/folder/estimate; people the model names must
     appear in the text; the model can't add a time unless the user used time words.
   - Live chips are rule-based; the model refines after a 650 ms pause; if Save
     happens first, the saved task is refined in the background unless the user
     edited a chip.
   - **Not verified:** the exact Foundation Models API surface against the real
     SDK (written from Apple's docs), model output quality, latency.
2. **Rule parser upgrades** – stated durations ("for 2 hours", not "in 2 hours"),
   10 % / 5 min buffer, sensible default durations, title cleanup ("remind me
   to…", date words removed), whole-word folder keywords, part-of-day times,
   "5pm" typed after 6 pm means tomorrow, extra name heuristics.
3. **Journal playback** – play/pause, scrub, back 10 s, time readout, missing-file
   state, search, typed notes, copy text, show in Finder, delete (removes audio).
4. **Patterns (usage insights)** – opt-in, local, 30-day auto-prune, pause for an
   hour, exclude an app (and forget its data), delete all, idle detection (5 min,
   no permission), sleep/wake handling. Shows: calm observations (rhythm,
   longest unbroken stretch, steadiest/busiest switching hour, focus time,
   comebacks, top app share), hour-of-day chart, where time went. Focus/comeback
   stats show even with tracking off.
5. **UI polish** – glass cards, gradient accent, soft buttons, Spotlight-style
   capture panel with editable chip menus (folder, when, duration, people), menu
   bar label with current/next, menu bar window with time-left bar, Now line with
   the time, duration-proportional blocks, Any time / Coming up / Whenever / Done
   today sections, context menu (focus, hard, move to tomorrow, rest, delete),
   reminders scheduled for timed tasks. All copy moved to `Copy.swift`.

## Still light or stubbed (honest list)

- **Wake word ("Yapi, do this")**: not built.
- **Remote API parser**: placeholder only, no UI, not called. Intentional.
- **Remote body doubling with friends**: not built, intentional.
- **Pet**: emoji moods only (no art/animation set). Never decays.
- **App icon**: empty icon set (Xcode will warn, not fail).
- **Hotkey**: fixed ⌘⇧Space, not user-configurable.
- **Folders**: the five defaults; no UI to add/rename folders. The model's folder
  choice is a fixed enum.
- **Learning real durations** from history: not built.
- **No unit test target** in Xcode; only `LogicChecks/`.

## Things most likely to need a fix on first build

- Foundation Models signatures (`GenerationOptions(temperature:)`, `@Guide(description:_:)`
  with `.range`, `@Generable` enum) if the shipping SDK differs from the docs.
- `MenuBarExtra` label view using `@Query` (should work; if the label stays
  static, fall back to a plain icon).
- SwiftData relationship macros with inverses (`\Person.tasks`, `\FocusSession.task`).
- Swift 6 language mode is **not** enabled (`SWIFT_VERSION = 5.0`); concurrency
  warnings are expected, not errors.
