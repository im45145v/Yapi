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

## Runtime check, 1 Dec 2026 (MacBook Air, macOS 27.0.1, Xcode 27.2)

The Debug build launched, created a status item scene, registered Foundation
Models availability, and seeded the five folders. First-run issues found:

- `openMainWindow()` only ordered front a window that already existed, so
  reopen did nothing. It now posts `yapi.openMain`, and `MenuBarLabel` (always
  in the hierarchy) calls `openWindow(id: "main")`.
- Menu bar label is icon-only (`circle.hexagongrid`). The Label + `@Query`
  version was not visible in the menu bar.
- `yapi://capture` and `yapi://open` URL scheme, so capture and the main
  window can be opened without Accessibility.
- `RegisterEventHotKey` status is logged. Automatic termination is disabled
  while the app runs.
- Local Debug builds must keep ad-hoc signing **with** the entitlements
  (`CODE_SIGN_IDENTITY=-`). `CODE_SIGNING_ALLOWED=NO` dropped the sandbox;
  the store then landed in `~/Library/Application Support/default.store`.
  With entitlements it is in the app container.

## Compact + hands-free pass (1 Dec 2026, late)

Ashish: "its occupying too much space … i would like compact … also want it to
make hands free if possible". Written on the Linux box, **not yet built or run
on the Mac**. Every Swift file passes `swiftc -parse`; `LogicChecks/run.sh`
passes (now includes his two runtime examples).

### Compact
- Capture is now a borderless bar, **420 pt wide, ~48 pt tall** (one line).
  It grows by ~22 pt only when there is a chip row (typing) or a confirmation
  row (after saving), plus one caption line if voice is off. Was a 560 × 260
  card. The panel follows the SwiftUI size (preference key → `fit(contentSize:)`)
  and keeps its top edge still.
- The main window never opens by itself: `applicationShouldHandleReopen`
  returns `false`; `yapi://capture|listen|type` only show the bar; unknown
  `yapi://` hosts do nothing; a main window SwiftUI creates/restores at launch
  is closed unless something explicitly asked for it. It opens only from the
  menu bar window's Today/Focus/Journal/Patterns buttons or `yapi://open`
  (`today`, `focus`, `journal`, `patterns`).
- Menu bar stays icon-only. Its window is now ~260 pt wide: date + pet, Now/Next
  as one line each (thin progress bar for Now), "Speak a task" / "Type a task",
  a row of four small section buttons, gear + power icons.

### Hands-free
- ⌘⇧Space opens the bar already listening (on-device `SFSpeechRecognizer`,
  `requiresOnDeviceRecognition = true`; if this Mac can't do on-device
  recognition, voice is treated as off, never server dictation).
- Stops on its own ~1.4 s after the last new word (30 s cap). If nothing is
  heard for 7 s it switches to typing with one calm line.
- Then: rule parse at once, on-device model capped at 3.5 s, save. No click.
- Confirmation row: ✓ title, folder, time only if one was said, length only if
  one was said, up to two people. Small icon buttons: Say again (re-listens,
  replaces the task), Edit (typed field prefilled, replaces), Undo (deletes).
  Fades after 4 s; stays while the pointer is over it.
- Esc, or ⌘⇧Space again, cancels at any point before saving (closing the panel
  drops its view, which stops the mic). After saving, Esc just closes.
- Typing any key while listening hands over to the typed field. Clicking the
  waveform does the same; the mic icon in typing mode starts listening.
- Speech/mic not allowed → typed bar with "Voice is off in System Settings, so
  type it here." First use shows the macOS prompts.
- Settings → General → "Hotkey starts listening" (on by default) to go back to
  typed-first. No wake word: hotkey-to-listen is the hands-free path.
- Saving a task never sends a message or email.

### Parser
- No person from a leading verb: names are stripped of Email/Ask/Call/Text/
  Message/… (`TextRules.cleanName`), and NLTagger's "Email Ashish Mala" becomes
  "Ashish Mala". The verb heuristic now matches "Email Ashish" as well as
  "email Ashish".
- Names take the spelling in the input (`spellingInInput`, whole words only).
  A model "Ashish Mala" is dropped when the input says "Ashish Malla".
  "Ashish" inside "Ashish Malla" folds into one person.
- No invented duration: the model no longer has an `estimatedMinutes` field.
  A length is kept only when said ("for 20 min"); otherwise the task keeps a
  quiet 30 min for layout, `TaskItem.durationWasStated = false`, and no UI
  shows that length (capture chips, confirmation, timeline).
- Title keeps the ask: the model title is accepted only if it starts with the
  same word as the rules title, keeps every name, and ≥75% of its words are
  the user's. "Respond to email" and "Find out why Prem…" are rejected; the
  saved titles become "Email Ashish Malla saying that he is a good boy" and
  "Ask why Prem is not responding to me".
- Rules still win on explicit dates and stated durations; the model still
  can't add a time without time words.
- Today: "Any time today" now also holds undated tasks captured today (newest
  first), so a fresh untimed capture is never invisible. Older undated tasks
  stay under "Whenever".

### Not verified at runtime
- Panel resize via the size preference, top edge staying put, borderless panel
  taking key focus for typing (`canBecomeKey` is overridden).
- Silence timing feel (1.4 s) and whether the final recognizer words arrive
  within the 350 ms grace after stopping.
- `dismiss()` closing the MenuBarExtra window before the bar appears.
- Closing a launch-restored main window (0.2 s / 0.8 s checks).
- New SwiftData attribute `durationWasStated` (has a default, so lightweight
  migration is expected).
