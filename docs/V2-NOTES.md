# Yapi v2 notes

Branch `yapi-v2`. Written on a Linux box without Xcode, so **nothing here has
been compiled against the macOS SDK yet**. Pure-Foundation logic was compiled
and run with Swift 6.1.2 on Linux (`LogicChecks/run.sh`, all checks pass).
Every Swift file passes `swiftc -parse` (syntax only).
That summary describes the first pass only. Later sections are dated and say
what CI built; since 13 Dec the macOS CI job builds the app and runs the
LogicChecks, including the real capture parser.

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
- **Pet**: an SF Symbols cat with a small mood symbol (no emoji, no art set). Never decays.
- **App icon**: empty icon set (Xcode will warn, not fail).
- **Hotkey**: changeable in Settings since v2 (see "change the capture shortcut" below).
- **Folders**: your own folders since v2 (see "Your own folders" below).
- **Learning real durations** from history: built as a quiet suggestion only (see "Learning real durations" below).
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

## Multi-task, spelled your way, UX pass (2 Dec 2026, ~00:10 IST)

Ashish: "think from ux designer … add more features … sometimes i might tell
multiple tasks or things in same stretch". Then (after looking at another
dictation app): spelling list, local capture counts, searchable history,
languages. Built and run on his Mac (Debug, ad-hoc signed, sandboxed).

### Several tasks in one stretch (`TaskSplitter`)
- Splits only at clear boundaries: new lines, numbered/bulleted lists (must
  count 1, 2, 3), "and then" / "after that" / "and also", ", also|then|next|
  plus|and" + an action verb, a bare "also" between two actions, a new
  sentence that starts with its own action. Hindi "और फिर" / "उसके बाद" and
  Telugu "ఆ తర్వాత" are explicit markers too.
- Never splits a plain "and" inside one ask. Any part under two words joins
  its neighbour; if that leaves one part, it is one task. Unsure = one task.
- Each part is parsed on its own (folder, time, people), with all the
  grounded rules (no names from verbs, input spelling, no invented duration).
- Typing: the bar shows "3 tasks" and a short preview list as you type.
  Listening: the "N tasks" badge appears live. Hands-free still saves with
  no click (model budget 3.5 s for all parts together; the rest keep rules).
- Confirmation: "Saved 3. Type to add more, or esc" with one line per task
  (folder dot, title, time only if said, folder name). Hover a line: fix
  spelling (if it has a person), edit, remove. Undo all and Say more at the
  right. Fades after 4 s, stays while the pointer is over it.
- Keep going: typing on the confirmation starts the next line in the same
  stretch; the list grows. Return on an empty confirmation closes it.

### Spelled your way (`SpellingCorrections`)
- Local list of "heard as → spell it" pairs (UserDefaults, this Mac only).
  Applied to the capture text before parsing, whole words only, longer
  phrases first. Words not in the list are never touched.
- Add from Settings → Spelled your way, or from the confirmation (hover a
  task with a person → "Aa" → type the right spelling). Word-by-word when the
  word count matches, so "Mala → Malla" helps every "Mala" after.
- The list (plus known people) is passed to the recognizer as
  `contextualStrings`, so on-device speech leans toward those spellings.
- Not seeded: Yapi does not know anyone's name until it is added.

### Capture history and counts (`CaptureRecord`)
- Every capture stretch is kept: what was heard, the corrected text, spoken
  or typed, language, and how many tasks came out. New SwiftData model.
- Journal → Captures: searchable list by day (heard and corrected text).
- Patterns → "How you capture": captures, tasks, spoken, typed, days with
  captures, and a 12-week grid. Shown only when Patterns is turned on, uses
  only CaptureRecords (counting from the first one), never other apps.
- Menu bar shows a quiet "N captured today" when there are some.
- Export includes captures and the spelling list; Delete all clears both.

### Languages
- Settings → Voice → Capture language: lists only locales this Mac can
  transcribe on-device (`supportsOnDeviceRecognition`). Never a server.
  On Ashish's Mac today that is 5 English locales (en-IN, en-US, en-ID,
  en-PH, en-SA). Hindi is supported by Apple but not downloaded there;
  Telugu is not offered by SFSpeechRecognizer at all. No auto-detect: the
  on-device API doesn't offer it, so it is a setting.
- Non-Latin text is never sent to the on-device model (so it can't invent an
  English title); his words are kept, split on explicit markers/lists.

### UX pass
- Esc and typing: the bar now activates Yapi (`NSApp.activate()`), becomes
  key, and a local key monitor routes Esc to the bar (closes the spelling row
  first, else closes and cancels anything unsaved). Verified in-process.
- SwiftUI was creating the main Window for every `yapi://` link (then our
  sweep closed it). `.handlesExternalEvents(matching:)` on the Window stops
  that; no "closing unrequested window" lines appear any more.
- `yapi://type?text=…` opens the bar prefilled (Shortcuts-friendly).
- Menu bar Now/Next: hover a line for Done and Later (15 min, an hour, this
  evening, tomorrow) without opening Today. "Nice. One less thing." for 2.5 s.
  With nothing timed, it offers the newest any-time task for today.
- When-chip in the bar offers "In an hour" / "This evening" / "Tomorrow
  morning" right where he is. Today's context menu gains "Later this evening".
  Hovering a task in Today or the menu bar shows "You said: …".
- Voice-off note has an "Open Settings" link to Privacy → Speech Recognition.
- Relationship words (mom, dad, sister…) are folders, never people.

### Runtime evidence (MacBook Air, macOS 27.0.1, build 13)
- Launch: 0 Yapi windows. `yapi://type`: one 420 × 48 window, layer 3.
- Typing (in-process key events): bar grows to 72 (one task + chips) with
  the top edge fixed at the same place.
- Three-task line: preview and confirmation both 420 × 114.
- Esc closes the bar (window count 0). Undo all removes the tasks and the
  capture record (store back to his 4 tasks).
- Synthetic CGEvents from the shell can't reach any app here
  (`CGPreflightPostEventAccess() == false`), which is why earlier posted
  Esc/hotkey tests "failed". Debug builds have `yapi://debug-type?text=`,
  `debug-return`, `debug-esc`, `debug-undo`, `debug-state`,
  `debug-delete-last-capture` to test in-process. Release builds don't.

### Not verified at runtime
- Microphone / hands-free listening, the live "N tasks" badge, contextual
  strings, any non-English capture (no on-device Hindi on this Mac).
- Hover actions (fix spelling, edit, remove) and the spelling row: needs a
  pointer. Logic is covered by LogicChecks; the UI path is untested.
- Menu bar window, Settings, Journal → Captures, Patterns card: compiled, not
  opened (opening needs a click; the main window never opens by itself).
- Real ⌘⇧Space / Esc from the keyboard (only in-process events were used).

## Easy to leave, timeline, calendar, habits, cron (2 Dec 2026, ~01:00 IST)

**Written while the Mac was offline. Not compiled against the macOS SDK and
not clicked through.** Every Swift file passes `swiftc -parse`; the pure logic
(`CronSchedule`, `Recurrence`, `HabitParser`, `CaptureDraft`) compiles and runs
in `LogicChecks` (121 checks, all pass).

### Easy to leave
- Esc, a click anywhere else, or ⌘⇧Space again closes the bar at once. No
  question, no "save?" prompt. Things already saved stay saved.
- Click-away: `AppDelegate` watches `didResignKey` on the capture panel and
  closes it after a 0.25 s grace period. Not while a system permission prompt
  is up (`CaptureBarState.holdOpen` during `ensureAccess()`).
- Unsaved words (typed, or heard but not yet saved) are parked
  (`CaptureDraft`, UserDefaults, local) for 15 minutes. Next time the bar
  opens it shows one line, `Pick up "…"?` with **Bring back** and **x**. It
  never fills the text in by itself, and after 15 minutes the words are
  quietly forgotten. Chosen over "always restore" (surprising: an old thought
  in a fresh bar) and over "drop it" (an accidental click would lose a
  thought). While editing an already-saved item nothing is parked, so
  bringing it back can't make a duplicate.

### Habits and repeats
- New `Habit` model (every field has a default, so the store migrates
  lightly). One row per habit; a `Recurrence` (JSON) decides each day whether
  it happens. No pre-made tasks. Check-ins are a list of day keys. Missed days
  are not stored and nothing shows them. The pet only smiles on a check-in.
- Capture: each part of a stretch goes through `HabitParser` first. "every
  morning", "daily", "every day", "weekdays", "weekends", "every Monday",
  "on Mondays and Thursdays", "every other day", "every 3 days", and a leading
  five-field cron ("0 8 * * * eat almonds") make a habit. "on Monday" or
  "tonight" alone stay one-off tasks.
- Time only if said: "at 8", "7pm", "7:30". A bare "at 1" to "at 6" reads as
  PM. "every morning" / "after lunch" stay words and only place it on the day;
  no reminder clock is invented.
- The bar previews a habit with a green repeat chip ("Weekdays, after lunch")
  and lists it in the confirmation with the same mark. Undo / drop / edit work
  for habits too. Multi-task still works: "eat almonds every morning and then
  email Ashish Malla" saves one habit and one task.
- Editor sheet (Calendar → New habit, or click a habit / Edit in its context
  menu): name, Every day / Weekdays / Chosen days / Every few days / Cron,
  an optional time, and an optional gentle reminder (needs a time).

### Cron and reminders (local only)
- `CronSchedule`: minute hour day-of-month month day-of-week, with `*`, lists,
  ranges, steps and day/month names; Sunday is 0 or 7; day-of-month and
  day-of-week combine with OR like real cron. Has `next(after:)` and plain-word
  descriptions. Every habit also stores its cron form in `Habit.cron` when one
  exists ("0 8 * * *", "0 19 * * 1").
- `HabitReminderScheduler` is Yapi's own scheduler: while Yapi runs it queues
  each reminder habit's next 6 times as one-shot `UNCalendarNotificationTrigger`s
  (40 max across habits, macOS allows 64 per app), skips a day already checked,
  and refreshes on launch, every 30 min, at midnight, and on any habit change.
  Passive interruption level, no sound.
- No launchd, no cron daemon, no sudo, no network. Notifications already
  queued still arrive if Yapi is quit (macOS delivers them), which covers
  about a week; after that they resume when Yapi runs again. A user
  LaunchAgent could later read `Habit.cron`; none is installed.

### Timeline
- Today can show any day (`AppState.viewingDay`), with ‹ › to step days and
  "Back to today". Now line only on today.
- Habits are separate from tasks: any-time habits sit in a "Today's habits"
  row of green dashed pebbles; habits with a time join the river as a dashed
  green row with a repeat mark. Check circle, no strike-through.
- Overlaps: a timed task that starts before the one above ends is nudged in
  18 pt and says "Same time as the one above".
- "Done that day" for other days; "Any time today" unchanged.

### Calendar (new sidebar section, menu bar door, `yapi://calendar`)
- Month: Monday-first grid, folder-coloured dots per day (open filled, done as
  rings), "+n" when busy, a small repeat mark with "checked/total" habits for
  past days and today (just the count for future days). Today ringed in accent.
- Week: light time grid (7 AM to 11 PM, stretches if needed), any-time items
  and habits above each column, blocks by folder colour, habits dashed green,
  overlapping blocks nudged right, a Now line in today's column.
- Clicking a day (or a week column) opens that day's timeline in Today.
- Habit list card under both views, with New habit.
- Never opens by itself: only the sidebar, the menu bar door, or the URL.

### Menu bar
- A Calendar door (five small doors now) and one habit line: the next
  unchecked habit for today, "n of m habits", and a check button.

### Needs a Mac compile and click-through
- Everything in this section. Most likely compile nits: SwiftUI type-checking
  in `CalendarView` (long view builders), `@MainActor` inference for
  `toggleHabit` called from view closures, and the `Habit` lightweight
  migration on the existing store.
- Click-away: confirm a chip `Menu` in the bar does not count as "clicking
  away" (it shouldn't: menus don't take key), and that the first-run mic
  prompt doesn't close the bar.
- Five menu bar doors fit in 260 pt (labels scale to 0.8 if needed).
- Reminders: grant notifications, make "eat almonds daily at 8" with a reminder,
  check `getPendingNotificationRequests` shows `habit-…` entries.

## Mac run of a2b2e37 / 0e1bf4e (2 Dec 2026, ~00:50 IST)
- `BUILD SUCCEEDED` first try. Launch: 0 windows. `yapi://type`: 420x48 bar.
  Habit and habit + task captures saved correctly. `yapi://calendar` opened
  only on request. Screen was locked, so no screenshots. Bar reported
  `key=false appActive=false` (likely the lock).

## Fixes and smaller functions (2 Dec 2026, ~01:20 IST). NOT Mac-compiled yet
The Mac screen was locked, so this was only `swiftc -parse` + LogicChecks
(149 checks pass).

Fixes
- Bar focus: activation retried at 0, 80, 250, 600 ms until the bar is key.
- `HabitReminderScheduler`: `@preconcurrency import UserNotifications`, no
  captured center (the two Sendable warnings).
- Undo after the bar fades: menu bar shows "Undo last capture" for 10 min
  (`RecentCapture`). The bar's Undo all uses the same path. Undo also removes
  people first named in that capture who have no other tasks.
- Click-away ignores focus changes while a chip menu (NSMenu) is open.

Functions
- Talk about what exists (`CaptureCommand`, `ItemMatcher`, `CaptureActions`):
  "I finished the Maggi", "done with the essay", "mark call mom as done",
  "move the SORM assignment to tomorrow", "push call mom to friday at 5pm",
  "postpone gym tonight", "skip almonds today", "no almonds today". It matches
  an open task or habit by shared words (most of what he said must be in the
  title). It changes that item and never creates a duplicate. With no clear
  match, nothing changes; the bar says so and offers "Save as a task".
  Skipping a habit marks it "Resting today" (no reminder, not counted).
  Skipping a task moves it to tomorrow. Each change can be undone.
- Bar keys: Return saves, Esc leaves, Up / Down move a time he already said by
  15 min (ignored when there is no time).
- Bar confirmation, on hover: tasks get Tomorrow / edit / drop (and spelling);
  habits get edit / drop; changes get undo (drop).
- Quiet one-off reminders: only when he said a clock time, said "remind", or
  set the time himself. No sound. Existing timed tasks without that flag no
  longer get new reminders.
- Calendar week blocks: right-click for Done / Not done yet / Move to tomorrow
  (tasks) or Done today (habits), and Open this day.
- Habits: Skip today / Back on today in the habit context menu and the menu
  bar habit line; checking a resting habit clears the rest. The pet never decays.

## List, Habits tracker, optional Mac Calendar (3 Dec 2026). NOT Mac-compiled yet
Written with the Mac offline: only `swiftc -parse` on every file and LogicChecks
(149 pass; nothing in this change is pure logic, so no new checks).

- **List** (sidebar, menu bar door, `yapi://list`): open / today / upcoming /
  any time / resting / done, a folder menu and a search. Older open tasks sit
  under "From earlier days" (never "overdue"). Row: check, folder dot, title,
  people, when, folder; right-click has the usual task menu.
- **Habits** (sidebar, menu bar door, `yapi://habits`): today's habits to tick
  (skip and resting as before), every habit with its schedule in words, a
  two-week strip (filled = checked off, moon = resting, plain ring = on the
  schedule, nothing otherwise; no streak, no red), paused habits apart, calm
  empty state, New habit sheet. Voice capture of habits is unchanged.
- **Menu bar**: doors are now Today, List, Calendar, Habits, More (Focus,
  Journal, Patterns). Needs a look at 260 pt.
- **Mac Calendar (optional)**: Settings toggle, default off. EventKit read only
  (`requestFullAccessToEvents`), shown in Today as "From your Mac Calendar".
  Google events appear only if Google is added in System Settings > Internet
  Accounts. Nothing is stored, sent or edited. Entitlement
  `personal-information.calendars` and `NSCalendarsFullAccessUsageDescription`
  added. See `docs/INTEGRATIONS.md` (EventKit vs later Google OAuth vs Composio).
- Needs a Mac compile and click-through: all of the above; the calendar
  permission prompt; whether the sandbox entitlement is enough for EventKit.


## Evidence-informed methods (3 Dec 2026, branch yapi-v2-methods)

**Written on a Linux box without Xcode.** SwiftData schema changes are
additive (defaults on all new fields) for lightweight migration. Logic tests
pass in LogicChecks. No Mac compilation yet.

Ten evidence-based features, framed as helpful habits (not medical treatment):

1. **Implementation intentions** (Gollwitzer): optional "When ___, I'll ___"
   field on tasks, shown on task rows and in Today.
2. **Behavioral activation (tiny next step)**: when stuck or task open a while,
   suggest/write one step under 2 minutes; optional 1-5 mood before/after.
3. **Time estimation practice**: optional estimate when starting; Yapi times it;
   gentle weekly "your guesses vs actual" insight (no red, no scores).
4. **Body doubling**: focus session where the pet works beside you, with
   optional start intention and end check-in.
5. **CBT thought check**: procrastination prompt (worry, kinder version,
   smallest step). Kept on this Mac and in exports, and shown read-only under
   "Thought checks" in Journal (see the dated section below); the smallest
   step becomes the task's tiny next step.
6. **Flexible pomodoro**: 10/15/25 min; at end offer "keep going" (hyperfocus
   friendly) or "take a break".
7. **Habit stacking** (Tiny Habits): habits can have "After I ___" anchor.
8. **Launch at login** via SMAppService (off by default).
9. **Gentle reminders** via UserNotifications: opt-in, action-worded, max a few
   per day, quiet hours (10 PM – 8 AM default).
10. **Weekly review** (5 min): pick 3 things for the week, no guilt list of
    misses.

New models: `PomodoroSession`, `ThoughtCheckEntry`, `WeeklyPlan`.
Extended `TaskItem`: `implementationIntention`, `estimatedMinutes`, `actualMinutes`,
`estimateRecordedAt`, `tinyNextStep`, `tinyStepMoodBefore`, `tinyStepMoodAfter`,
`tinyStepCompletedAt`, `stuckMarkedAt`.
Extended `Habit`: `anchorBehavior`.

Services: `TimeEstimationTracker`, `GentleReminderService`, `WeeklyReviewService`.
Backup schema bumped to v2; older backups still import.
Logic tests: estimation stats, reminder throttling, weekly review date math,
backup round trip.
Doc: `docs/METHODS.md` with plain-language research citations.

Hard rules: bar stays compact; main window never opens by itself; no streaks,
shame, or "overdue"; pet never decays; never start the mic; capture never sends
email; no launchd/sudo; no network calls for these features; all settings off
by default where they cause notifications or login items; SwiftData changes
additive/lightweight-migration safe.

**Not verified**: UI views (not built yet), Settings integration, Today/task
context menu, actual Mac compilation.

## 3 Dec 2026: optional Google Calendar (Composio), calendar helper, backup

- **All optional, all off by default.** With the toggles off Yapi behaves
  exactly as before: no network, no calendar card, no "Add to Google
  Calendar" in task menus.
- **Google Calendar through Composio**: Settings section with key (Keychain
  only), Connect (opens Composio's Google sign-in in the browser), status,
  Disconnect, "Show my Google events in Today". Details and the privacy note
  (data passes through Composio's servers) in `docs/INTEGRATIONS.md`.
- **Calendar helper (AI)**: "add to calendar: meeting with Prem tomorrow 4pm
  for 30 min" in the bar shows a confirmation card (title, date and time,
  length). Only a click on "Add to Google Calendar" creates the event (no
  guests, no Meet link, no emails). Return never creates it. Task right-click
  has "Add to Google Calendar...". Parsing is on-device.
- **Move to a new Mac**: export/import a readable `.yapibackup` JSON with
  schemaVersion; merge (dedupe by id) or replace (safety copy first); optional
  daily export to a picked folder. See `docs/BACKUP.md`.
- Entitlements added: `network.client` (Composio only), `files.bookmarks.app-scope`
  (daily backup folder).
- Built and installed on the Mac on 3 Dec. LogicChecks: all passed, with new
  event-parser and backup round-trip checks. The bar card was checked live:
  it shows, Return does not save or create anything, Esc closes. Composio
  calls are not verified end to end (needs his key and Google sign-in).

## Calendar events in Week and Month (13 Dec 2026, branch yapi-v2-calendar-events)

Written without a Swift toolchain; see the PR for what the CI build checked.

- With Settings > Mac Calendar on, the Calendar view now shows those events
  too, read only. Week: timed events are blocks in the calendar's own colour
  with a small calendar mark (lighter fill than tasks, hover shows the time
  and calendar), all-day events sit in the any-time row. Right-click on an
  event only offers "Open this day"; Yapi never changes an event.
- Month: a quiet calendar mark with how many events that day; hover lists up
  to four.
- An event across midnight shows on both days, cut at midnight. Google
  events Yapi already loaded for Today are merged in, and the same meeting
  seen in both places shows once (same title and start minute).
- `MacCalendarService.events(in:)` reads the store once for all visible days.
- Pure rules in `Core/Calendar/CalendarEventLayout.swift`, checked in
  LogicChecks. Settings toggle now says "in Today and Calendar".

## Your own folders (13 Dec 2026, branch yapi-v2-folders). NOT Mac-compiled yet

Written on a Linux box with no Swift toolchain (the download site is blocked
there), so **nothing in this change has been compiled or run**, not even
`swiftc -parse` or `LogicChecks`. New checks were added to `LogicChecks` for
the pure logic; run `LogicChecks/run.sh` on the Mac first.

- **Settings > Folders**: every folder in order with its icon, colour and how
  many words point to it. Move up / down, Edit, New folder (12 at most,
  Inbox included). Inbox is always last, can't be renamed or removed, and has
  no words; its colour and icon can change.
- **Folder editor sheet**: name, a soft colour palette (no red), an icon grid,
  "Words that point here" (comma separated, whole words, lowercased, no
  duplicates), a note when a word is also used by another folder, and
  "Try a note": type a sample and see which folder it would go to with the
  words as they are in the sheet.
- **Rename**: every task (`inferredFolder`) and habit (`folderName`) with the
  old name moves to the new name.
- **Remove**: asks first ("3 tasks and 1 habit in it will move to Inbox.
  Nothing is deleted."). Tasks and habits go to Inbox; nothing is deleted.
  The removal runs after the sheet has closed, so no view reads a deleted row.
- **Capture uses them**: `FolderCatalog` is a plain-value copy of the folders,
  loaded on launch (`FolderStore.prepare`) and after every folder change,
  backup import and "Delete all". The rule parser classifies with it; folder
  colours and icons come from it, so his own colours show everywhere.
- **On-device model**: its folder enum stays the five defaults. Each default
  folder keeps a `modelKey` ("work", "friends"...) through renames, so the
  model's "work" lands in "Job" if he renamed it, and is ignored if he removed
  that folder. A folder he made himself, found by his own words, always beats
  the model's guess (the model can't know it exists).
- **SwiftData**: one new attribute, `Folder.modelKey: String? = nil`, so the
  store migrates lightly. On launch, stored default folders get their key by
  name (once).
- **Backup**: folders carry `modelKey` (optional, older files still import).
  Import never gives two folders the same key.
- List's folder menu has "Edit folders..." (opens Settings). If the folder
  being filtered is renamed or removed, the List shows all folders again.

### Needs a Mac compile and click-through
- Everything above. Most likely compile nits: `FoldersSettingsSection.swift`
  (long view builders, `confirmationDialog` with a String title, `TextField`
  with `axis:`), `SettingsLink` inside the List's `Menu`.
- The `Folder.modelKey` lightweight migration on his existing store.
- Rename and remove on real data: tasks and habits follow; Today, List,
  Calendar and the capture bar's folder chip show the new name and colour.
- A capture right after adding a folder lands in it by its words.

## 13 Dec 2026: welcome back after a real gap (branch yapi-v2-return). NOT Mac-compiled yet

- **Problem**: the gap was only measured at process launch, and "last
  opened" was only written at launch and when the main window appeared.
  With launch at login Yapi runs for weeks, so a 5 day absence never showed
  the welcome back card. The gap also counted 24 hour periods, so Mon 23:00
  to Wed 01:00 was 1 day (no card). Auto-rest of stale undated tasks only
  ran at launch.
- **Now**: `AppState.noteEngagement()` runs on every visit: the menu bar
  window appearing, the main window appearing, and a capture being saved
  from the bar. It compares the last visit with now **before** recording the
  new one (same `yapi.lastOpened` key), counting calendar days (start of day
  to start of day), and sets `showingReturnCard` for a gap of 2+ days. It
  never opens a window: the card waits in Today, and the existing quiet
  "Welcome back" line shows in the menu bar until he presses Continue on the
  card. Launch still checks the gap but no longer records a visit, because a
  launch at login isn't him using Yapi.
- **Auto-rest** still runs at launch and now also on the first visit of each
  calendar day. Same rule (undated, untouched for more than 14 days), still
  nothing deleted. It only saves when something changed.
- **`Core/Ranking/ReturnLogic.swift`** (Foundation only): `isReturn`,
  `isFirstEngagementOfDay`, `shouldRest`, `ReturnCandidate` with the score
  moved out of `RankingService` (same weights: real deadlines, then people
  waiting, then recently touched, plus returns), and `top(_:max:)` with a
  stable tie-break (newer `createdAt` first, then id). `RankingService` maps
  `TaskItem` to `ReturnCandidate`. LogicChecks cover the gap cases, ranking,
  the cap of 3 and resting.

### Needs checking on a Mac

- Whether `MenuBarContentView.onAppear` fires on **each** open of the
  MenuBarExtra window (`.window` style), or only the first. If only the
  first, a long absence with the app running is still caught by a saved
  capture or the main window, but the menu bar line would lag; a fix would
  be to listen for the extra's window becoming key.
- That the card shows in Today after leaving the clock forward 2+ days (or
  setting `yapi.lastOpened` back with `defaults write`) without relaunching.
- That auto-rest from the main context updates Today and the list right away.
- That the main window still never opens by itself (nothing here opens it).

## Learning real durations

Research brief §1.1: log how long things really take and suggest durations later, locally.

- **Real time, not wall clock.** Ticking a task now records `actualMinutes` from the
  focus sessions on that task (sessions that ended after the guess, if there was one).
  With no focus time it uses the time since the guess only when that is under 4 hours
  and on the same calendar day; otherwise it records nothing (0). Before, a 30-minute
  guess on Monday ticked on Wednesday recorded about 2880 minutes. Tasks with focus
  time but no guess now also record `actualMinutes`, so there is more to learn from.
- **Median, not mean.** The "Your guesses vs actual" insight uses the median of
  actual/guess ratios and skips tasks with no real time, so one odd task can't flip it.
- **Suggestion.** "Guess how long" shows "Similar tasks took about N min" with a
  "Use this" button once at least 3 finished tasks share a kind (first verb-ish word
  plus folder, Latin letters only). Median, rounded to 5, kept to 5 to 180. It only
  fills the guess when tapped. `duration` and `durationWasStated` are never touched,
  so Yapi still never invents a duration.
- No new SwiftData fields. Pure logic in `Core/Methods/DurationLearning.swift`,
  checked in `LogicChecks`. Insight copy moved to `Copy.swift`; `petCheering` and
  `pomodoroTimeUp` lost their exclamation marks.

Check on a Mac:
- It builds (`@Query(filter: #Predicate<TaskItem> { $0.completed && $0.actualMinutes > 0 })`
  in `EstimateEntryView`, and `TaskItem.complete()` reading `focusSessions`).
- Guess 20 min, run a focus session on that task, tick it: `actualMinutes` matches the
  focus minutes. Guess, wait past midnight with no focus, tick it: nothing recorded.
- After 3 finished "write" tasks in one folder, "Guess how long" on a new "write" task
  in that folder shows the suggestion, and "Use this" only changes the stepper.
- Old data recorded under the wall-clock rule stays as it was; the median keeps those
  outliers from flipping the insight; the suggestion skips any 4 hours or more with no
  focus session.

## Focus in the menu bar, one-click start, crash recovery (13 Dec 2026, branch yapi-v2-focus-menubar). NOT Mac-compiled yet

- **Time in line of sight** (research 1.1, 1.2, 1.6): while a focus session
  runs, the menu bar's Now line shows the intent, "12m left" and a thin bar
  that drains. Hover shows +5 min and End. End uses the same path as the
  Focus screen and shows "You worked 12m" in the card for a few seconds.
  Time up is a quiet "Time's up" line, no sound, no colour change.
- **One-click start**: hovering a Now / Next / Any time task shows a timer
  button, "10 min on this". It starts a 10-minute session on that task; the
  intent is its tiny next step if one is set and not done, else its title.
  Hidden while a session is running. The main window stays closed.
- **One shared path**: `Core/Focus/FocusSessions.swift` starts, extends and
  ends sessions for both the Focus screen and the menu bar. +5 now counts
  from now once time is up (before, +5 after time up could still read
  "Time's up").
- **Quit or crash**: at launch, open sessions are found (fetch all, filter in
  Swift). The newest focus session resumes if it is still inside its planned
  time plus 15 minutes; every other open focus or flexible-timer session is
  closed with min(time passed, planned), never negative. Nothing is deleted.
- **Pure math** in `Core/Focus/FocusClock.swift`, checked by LogicChecks
  (midway, past planned, relaunch at 10 of 25 minutes, relaunch 5 hours later,
  start in the future, +5 after time up).

**Needs a Mac click-through**
1. Start a session from the menu bar timer button on a Now or Next task: the
   Now line switches to the intent with "10m left" and a full bar; no window opens.
2. Leave the menu bar open a minute: minutes and bar update (every 5 s).
3. Hover the focus line: +5 min and the stop button fit in 260 pt without
   pushing the intent off; +5 changes "left" right away.
4. End from the menu bar: "You worked ..." shows in the card and fades; the
   Focus screen in the main window (if open) goes back to its start view.
5. Start in the main window's Focus screen, open the menu bar: same session.
6. Quit Yapi mid-session and relaunch within the time: the session is back in
   the menu bar and Focus screen. Quit, set the plan short or wait past it plus
   15 minutes, relaunch: no running session; Patterns counts the planned time.
7. Open the flexible timer sheet, start, quit the app: on relaunch that
   PomodoroSession has an end time.

## Draining bar and free gaps on the day timeline (13 Dec 2026, branch yapi-v2-timeline-drain)

Written without a Swift toolchain; the CI build is the first compile.

- The block that is on now shows a thin bar under its title that shrinks as
  the block runs (soft periwinkle on a faint track, never red). The "25m
  left" digits stay beside the chips, now in secondary grey instead of the
  accent colour. The bar does not animate when Reduce Motion is on, and
  VoiceOver reads it as "Time left in this block, 25m left".
- Under the Now line, one quiet line about free time, today only: "Free
  until 3:30 PM" when nothing is on and a block comes later, or "Free from
  2:00 PM to 3:30 PM" (or "Free from 4:00 PM") for the next stretch while a
  block is on. Gaps under 15 minutes are ignored. Timed tasks, timed habits
  and timed calendar events count as busy; overlapping ones are merged.
  Nothing shows when the rest of the day is already free.
- Past timed habits on the river now fade like past tasks (they did not
  before). Past tasks were already faded; nothing turns red.
- Two-step reminders were already in place (`NotificationService`: a quiet
  heads-up 10 minutes before, then a go-now at the start), so nothing was
  added there.
- Pure rules in `Core/Timeline/TimelineMath.swift` (phase, fractions,
  minutes left, free gaps), checked in LogicChecks.

What to check on a Mac:
- Today with a block running: the bar sits under the title, is about as
  full as the time left, and shrinks over a few minutes (the view refreshes
  every 30 seconds). With Reduce Motion on it steps without easing.
- The free-time line reads right before, during and between blocks, and is
  absent when nothing timed is left today. Times use the Mac's 12 or 24 hour
  setting.
- Past habits and tasks look faded, not alarming, in light and dark mode.

## Pet naps, effort and a tally that only grows (13 Dec 2026, branch yapi-v2-pet-and-tally)

Written without a Swift toolchain; the CI build is the first compile.

- Research brief 1.5 and 1.8. Pure rules in `Core/Companion/CompanionLogic.swift`,
  checked in LogicChecks: napping after about 3 hours away (or past midnight
  after an hour), a one-time "Oh, you're here. Good to see you." on the first
  look after a nap, effort points (hard +2, each return +1 up to 5), a tally
  that can only grow, and one small idle behaviour per day (even and odd days
  draw from different sets, so it changes every day).
- `CompanionService.rest()` is now used: a 5-minute check started at launch
  puts the pet to sleep when Yapi has not been looked at for a while (never
  during a focus session). Opening the menu bar window or the main window
  (or the main window becoming active) wakes it and greets once.
- Finishing a task: the reaction scales with effort (small, warm, big), never
  with how many things were done.
- Tally: "142 things done, came back 37 times" under the pet in the main
  window sidebar and as a card at the top of Patterns. Stored in UserDefaults
  (`yapiPetDoneTotal`, `yapiPetCameBackTotal`, no dots so `@AppStorage`
  updates). Counted in `TaskItem.complete()` (once per task, new field
  `countedInDoneTally`, default false) and `incrementReturn()`. At launch it
  is raised to at least what the tasks show, so earlier work and backups
  count. Never decreases; nothing missed is ever shown. Not in the backup
  settings (they only take `yapi.` keys), but the launch sync rebuilds it
  from the restored tasks.

What to check on a Mac:
- Build; LogicChecks `pet:` lines pass.
- Set `defaults write <bundle id> yapiPetLastSeen -date "2026-12-12 20:00:00 +0000"`,
  relaunch: the menu bar pet shows the nap, then on opening the menu bar
  window it wakes with the greeting; opening it again right away does not
  greet a second time.
- Does `.onAppear` on the menu bar window fire every time it opens? If not,
  the greeting only shows when the main window opens.
- Finish an easy task (short cheer) and a task marked hard (longer
  "That one took real effort." line).
- Sidebar and Patterns show the tally after the first launch, matching the
  finished tasks; reopen and finish a task again and the count stays the same.
- Idle line under the pet changes the next day.

## App cues for When / I'll plans (13 Dec 2026, branch yapi-v2-app-cues)

Written without a Swift toolchain; CI compiles it.

- Research 1.2: cue-based intentions are easier to act on than clock-based
  ones. A When / I'll plan like "When I open Xcode, I'll write one line" can
  now fire on its cue instead of staying text.
- New Settings section "When and I'll plans" with one toggle, "Nudge me when
  I open the app in my plan", off by default (`yapi.cues.nudgeOnAppOpen`).
- `Core/Notifications/CueWatcher.swift` listens to NSWorkspace's
  `didActivateApplicationNotification` only while the toggle is on (started
  at launch if on, started and stopped with the toggle). When an app comes to
  the front, it looks at open tasks whose When part names that app and posts
  one passive notification (no sound): title is the task, body is the I'll
  step. At most one per app switch, once per task per day (fired list kept in
  UserDefaults by day), never in the Gentle reminders quiet hours (22 to 8
  unless changed, applied even with the daily cap off). Only if notifications
  are already allowed; it never asks. No Accessibility, no AppleScript, no
  window opens, nothing leaves the Mac. Yapi's own activation is ignored.
- Pure rules in `Core/Methods/CueMatcher.swift`: "open / start / launch /
  switch to X" (also "I open X"), filler like "my", "the", "app" dropped, the
  object cut at words like "after" or "and", whole-word match against running
  app names (longest full name wins, else a part like "Chrome" for "Google
  Chrome"). Checked in LogicChecks.

To check on a Mac:
- In the sandboxed build, the workspace notification still arrives and
  `localizedName` is filled (log or a breakpoint in `appDidActivate`).
- The nudge shows as passive: in Notification Center, no banner sound, no
  focus taken from the app just opened, and the main window stays closed
  (also when the notification is clicked).
- Second switch to the same app that day: no second nudge. Toggle off: no
  nudges, observer removed.

## 13 Dec 2026: change the capture shortcut (branch yapi-v2-hotkey). NOT Mac-compiled yet

- **Settings > General** has a "Capture shortcut" row in place of the old
  read-only line. It shows the current shortcut (default ⇧⌘Space, written in
  Apple's ⌃⌥⇧⌘ order), a **Change** button and a **Reset** button. Change
  listens for the next key press with ⌘, ⌥ or ⌃ through an NSEvent local
  monitor (Yapi's own window only, so no Accessibility permission). Esc or
  Cancel stops listening. A plain key or Shift and a key is ignored and it
  keeps listening; the caption says what to hold.
- While listening, the current shortcut is unregistered, so it can be picked
  again, and registered again on Cancel.
- **AppDelegate** reads `yapi.hotkey.keyCode` and `yapi.hotkey.modifiers`
  (Carbon key code and modifier mask) at launch. `changeHotkey(to:)` does
  UnregisterEventHotKey then RegisterEventHotKey; if registration fails, the
  old one is registered again, nothing is saved, and Settings shows "That
  shortcut is in use. Kept the old one." It also watches UserDefaults, so a
  backup restored with Replace re-registers without a relaunch. If a saved
  shortcut can't be registered at launch, the default is used for that run.
- The default is stored as nothing at all (Reset clears both keys).
- The menu bar's Speak row and the Quick capture button hints show the
  current shortcut instead of a fixed string.
- **`Core/Shortcuts/HotkeyShortcut.swift`** (Foundation only): key code and
  Carbon mask, the default, validation (needs ⌘, ⌥ or ⌃; modifier keys alone
  and Esc are refused), display string, key names for letters, digits,
  Space, Return, Tab, F1-F12 and arrows (others read "Key N"), Carbon bits to
  and from symbols, encode/decode and load/save. LogicChecks cover all of it.

### Check on a Mac

- Settings > General > Capture shortcut > Change, press ⌃⌥K. The row shows
  ⌃⌥K and the menu bar's Speak row shows it too.
- Switch to another app (Safari, Finder) and press ⌃⌥K: the capture bar
  opens. ⇧⌘Space no longer does anything in Yapi.
- Change, then press a plain letter: nothing changes and it keeps listening.
  Esc stops listening and the old shortcut still works.
- Reset: the row shows ⇧⌘Space again and that works from another app.
- A taken combo: pick one another app already holds (for example ⌘Space if
  Spotlight has it, or ⌘Tab). Settings shows "That shortcut is in use. Kept
  the old one." and the old shortcut still works. (macOS doesn't always
  refuse a combo another app uses, so this may need a few tries to see.)
- Quit and reopen Yapi: the changed shortcut still works.

## Agent kit and copy rules in CI (13 Dec 2026, branch yapi-v2-agent-kit)

- `CLAUDE.md` at the root explains what Yapi solves, the owner's rules, the layout and how to check work without a Mac.
- `.claude/agents/adhd-ux-reviewer.md` reviews a diff against the no-guilt, time-visible, low-friction principles.
- `.claude/agents/ci-fixer.md` reads failed Checks logs and makes the smallest fix.
- `.claude/skills/yapi-feature/SKILL.md` is the end to end recipe for a feature.
- `scripts/copy_lint.py` checks every string in `Copy.swift` for dashes, exclamation marks, emoji and the banned words listed at the top of that file. A new "Copy rules" job runs it on every PR.
- No app code changed, so nothing needs checking on a Mac.

## Fixes from a review of today's merges (13 Dec 2026, branch yapi-v2-fixes). NOT Mac-compiled yet

Written without a Swift toolchain; the CI build is the first compile.

- **Delete all and Replace import no longer leave a dangling focus session.**
  Both delete every FocusSession (Delete all through a second ModelContext,
  Replace through a batch delete) while `AppState.activeFocusSession` could
  still point at one that the menu bar reads every 5 seconds. Both now call
  `FocusSessions.releaseActive()` first, which clears the active session and
  `focusTaskID` and lets the pet settle. Yapi keeps no timer or notification
  of its own for a focus session (the views use `TimelineView`), so there
  is nothing else to stop.
- **Week grid fits blocks that end at or after midnight.** The grid's last
  row came from the hour of the block's end, so 23:00 to 00:00 gave hour 0
  and the grid stopped at 23:00 with the block drawn below it. Now
  `CalendarEventLayout.hourRows` gives row 23 for anything reaching the next
  midnight, `visibleHours` combines them (7 AM to 11 PM by default, kept
  inside 0...23), and a block's height stops at the bottom of its column.
- **A forgotten session can't inflate a task's real time.** An open focus
  session is counted for learning only up to its planned length
  (`FocusSpan.planned`), so "10 min on this" ticked 2 hours later records 10
  minutes, not 120. Ticking a task while the running session is on it now
  ends that session (`FocusSessions.endIfFocusing`), credited with
  min(time passed, plan) like a session closed at launch, so the menu bar
  stops showing it. `FocusSession.end()` (the End button) is unchanged.
- **Launch recovery after a normal quit.** `applicationWillTerminate` writes
  `yapi.focus.quitAt`. At the next launch a session that is closed is
  credited min(quit - start, plan) when the quit came after its start, else
  min(now - start, plan) as before (a crash). The key is cleared after
  recovery. Resuming a session still inside its plan plus 15 minutes is
  unchanged.
- **A few seconds of focus no longer beat the guess-to-tick time.** Focus
  time counts as the real time only from 60 seconds up; below that the
  existing same-day, under-4-hours wall-clock rule decides.
- **Reopening a task clears `actualMinutes`**, so ticking it again measures
  again (complete() only fills it when it is 0).
- Pure parts checked in LogicChecks (`fx` prefix). No existing check's
  expectation changed. No new SwiftData fields.

Check on a Mac:
1. Start "10 min on this" from the menu bar, then Settings, Delete all: no
   crash, the menu bar goes back to Now / Next with no focus line.
2. Start a session, then Settings, Backup, import a backup with Replace: no
   crash, no focus line afterwards.
3. Week view with a calendar event from 23:00 to 00:00 (and one 23:30 task of
   an hour): the grid runs to midnight and both blocks sit inside the column.
4. Guess 20 min on a task, start "10 min on this", leave it 15 minutes or
   more, tick the task: the focus line disappears from the menu bar and the
   task records 10 minutes.
5. Start a 25 minute session, quit Yapi after about 5 minutes, relaunch more
   than 40 minutes later: the closed session shows about 5 minutes, not 25.
   Force-quit (crash) instead: it shows 25 as before.
6. Guess 30 min, start and stop a session within a few seconds, tick the task
   about 30 minutes after the guess: it records about 30 minutes, not 1.
7. Tick a task, untick it, work longer, tick again: the second tick records
   the new time.

## 13 Dec 2026: accessibility pass (branch yapi-v2-a11y). NOT Mac-compiled yet

Nothing looks different for sighted users. Every change is an accessibility
modifier, a keyboard shortcut, or (only with Reduce motion on) a still circle.

- **VoiceOver labels.** Icon-only buttons now say what they do: day and
  period arrows, Done ticks in Today, the list and Welcome back, habit check
  circles, folder move up and down, spelling Remove, journal Back 10 seconds,
  the event card close button, and the menu bar icon itself ("Yapi").
  Decorative symbols (menu rows, section doors, chips, empty states, arrows
  between words, folder icons, insight icons) are hidden so VoiceOver no
  longer reads symbol names like "repeat" or "arrow right". Strings live in
  `Copy.swift` under `a11y...`.
- **Time in words.** The focus ring, the menu bar Now bar, the flexible
  timer and "25m left" lines read as "Time left, 12 minutes", not shapes or
  "25 m". New pure helper `Format.spokenMinutes` (same rounding as
  `Format.minutes`), checked in `LogicChecks`. Where time went in Patterns
  reads app name and minutes, not the bar.
- **Not by color alone.** Timeline rows say "Happening now" or "Earlier";
  Mac calendar rows the same; done tasks, habits and calendar blocks say
  "Done"; today's cell in Week and Month says "Today"; mood, weekday, folder
  colour and folder icon pickers mark the picked one as selected.
- **Things you could only click or hover.** The menu bar Now / Next line has
  VoiceOver actions Done, Snooze 15 minutes and Tomorrow (the buttons only
  appear on hover). Habit tracker rows, week day headers and month cells can
  be opened with VoiceOver.
- **Reduce motion.** The two circles that pulse with your voice (capture bar
  and journal recorder) stay still. Everything else already went through
  `DesignTokens.Animation`, which turns animations off, and the pet's bob
  already stopped repeating.
- **Keyboard.** Return and Escape now work in the method sheets (when, tiny
  step, thought check, guess how long, flexible timer, weekly review), the
  journal recorder (Escape) and the backup import sheet (Escape).

Check on a Mac (System Settings > Accessibility):
- It builds (`accessibilityAction(named:)`, `AccessibilityTraits.isSelected`
  ternaries, `accessibilityValue` with an empty string).
- VoiceOver on, menu bar window: the icon reads "Yapi"; the Now line reads
  title and "12 minutes left"; the bar under it reads "Time left, 12 minutes";
  VO actions menu (VO+Command+Space) on the Now line offers Done and the
  snoozes; rows and doors read their words only.
- VoiceOver on, Focus: the ring reads "Time left" with minutes, updating.
- VoiceOver on, Today: arrows read "Previous day" and "Next day"; the current
  block says "Happening now", earlier ones "Earlier"; Done buttons read "Done".
- VoiceOver on, Calendar: Week items say Habit, Task or Calendar event and
  Done; clicking a day header with VO opens the day.
- Reduce motion on: the pet sits still in Focus and the flexible timer; the
  capture bar and journal recorder circles do not pulse; the focus ring and
  menu bar bars step without easing.
- Return and Escape in each method sheet; Return in a multi-line field of the
  thought check saves (standard Mac behaviour; say if that feels too eager).

## Corrections teach the folder guess (13 Dec 2026, branch yapi-v2-folder-learning). NOT Mac-compiled yet

From the research brief (section 7): "Seed the parser with these keywords and
let corrections teach it locally."

- New `Yapi/Core/Folders/FolderLearning.swift` (Foundation only, in
  LogicChecks). When he puts a task in another folder than the guess, each
  meaningful word of the title gets one vote for the chosen folder.
  Meaningful: lowercased, punctuation gone, 3+ letters, no numbers, no stop
  or time words, and not already one of a folder's own words.
- Stored in UserDefaults `yapi.folderLearning.v1` as JSON text:
  word -> [folder key: votes]. Folder key: `m:<modelKey>` for the default
  folders (survives renames), `n:<lowercased name>` for his own. Renaming his
  own folder moves its votes; removing any folder drops them; keys of folders
  that are gone are ignored anyway. At most 500 words, least used pruned
  first. Being plain text under `yapi.`, it goes into backups like other
  settings. "Delete all" forgets it.
- Where it learns: the folder chip in capture (only when he picked a folder
  different from what the chip showed before his first pick, recorded at
  save), and a new "Move to folder" submenu in the shared task right-click
  menu (Today, List). A move also marks the task as his edit, so a late
  on-device refine doesn't move it back.
- Where it suggests: `RuleBasedParser.parseNow`, after explicit keywords. A
  folder's own words always win. Otherwise the summed votes suggest a folder
  only with at least 2 votes and at least twice the runner up; a tie or an
  Inbox lead suggests nothing. The chip stays soft. The learned folder is the
  rules folder, so `ParseMerger` treats it exactly like a keyword guess (the
  on-device model may still change a default folder, as before; his own
  folders stay). ParseMerger itself is unchanged apart from a comment.
- Settings > Folders: "Yapi has learned N words from your changes" and a
  "Forget what it learned" button (clears the key; folders and their words
  stay).
- No SwiftData model changes.

What to check on a Mac:
- Build; LogicChecks `fl:` lines pass.
- Capture "buy groceries", change the folder chip to Relationships, save. Do
  the same with "groceries for the week". Capture "groceries list": the chip
  now shows Relationships (with the on-device model on, it may still pick
  another default folder).
- Capture "groceries for the hackathon": Friends (the folder's own word wins).
- Right-click a task on Today and in List: "Move to folder" lists the
  folders, the current one greyed out. Move one and check the task's folder
  changes right away and stays after a minute.
- Settings > Folders shows the learned word count, updating while Settings
  is open after a capture; "Forget what it learned" sets it back to the
  empty line and the button greys out.
- Make your own folder "Gym", move "treadmill session" there twice, then
  rename the folder to "Fitness": "treadmill" now suggests Fitness. Remove
  it: "treadmill" suggests nothing.

## 13 Dec 2026: tomorrow's first thing (branch yapi-v2-first-thing). NOT Mac-compiled yet

Research brief §1.2 and §1.3: starting costs more than continuing, and a cue
placed where you act beats remembering at a time. So the first step of the day
can be chosen calmly the evening before and wait in the menu bar.

- **Opt-in.** Settings, "Tomorrow's first thing": a toggle "Pick tomorrow's
  first thing in the evening" (`yapi.firstThing.enabled`, off) and "Ask from"
  with 5 PM to 11 PM (`yapi.firstThing.eveningHour`, default 20).
- **Evening row.** From that hour, the menu bar window shows one quiet row
  under the date: "Pick tomorrow's first thing", up to three open tasks
  (the return ranking from `ReturnLogic`, scored as of the start of tomorrow)
  and "Not now". One click picks; the id and the day it is for go in
  `yapi.firstThing.taskID` and `yapi.firstThing.forDay` (yyyy-MM-dd).
  "Not now" stores the evening in `yapi.firstThing.dismissedEvening` and the row
  stays away until the next evening. No notification, no window opens.
- **Around midnight.** 00:00 up to 04:00 still counts as "tonight" for the day
  before: the row can still show, and a pick made at 00:30 is for that same day
  (it shows straight away).
- **Next day.** From midnight, the menu bar's now/next box shows it first as
  "First thing" with its tiny step (when it has one not yet done), and Today
  shows a small card at the top. It is left out of the lists below in Today and
  of the Now/Next/Any time lines in the bar, so it never shows twice. A timed
  first thing keeps its place on the river too.
- **Clearing.** Done (from the bar or the card), moved to tomorrow from the
  bar's Later menu, or the day passes: the pick clears silently. Done anywhere
  else hides it at once and clears it the next time the bar or Today appears.
  Nothing ever mentions a pick that was not done.
- No SwiftData changes. Pure rules in `Core/Ranking/FirstThingLogic.swift`
  (checked in LogicChecks: 7:59 vs 8:00 PM, 00:30, 03:59 vs 04:00, rollover,
  New Year, cleared after completion, suggestions). UserDefaults glue in
  `Core/Ranking/FirstThingStore.swift`, views in
  `Features/MenuBar/FirstThingViews.swift`.
- The three pick keys are plain `yapi.*` settings, so a backup carries them.
  On another Mac the id matches the same task after an import, or the pick
  simply clears.

Check on a Mac:
- It builds. Settings shows "Tomorrow's first thing" with the toggle off; turning
  it on shows "Ask from" with 5 PM to 11 PM, 8 PM selected.
- Set "Ask from" to the current hour. Open the menu bar: the row shows up to
  three open tasks and "Not now", above Now/Next. The bar stays 260 pt wide and
  long titles truncate.
- Press "Not now": the row goes and stays gone after closing and reopening the
  bar this evening.
- Pick one (after `defaults delete <bundle id> yapi.firstThing.dismissedEvening`):
  the row goes; nothing else changes tonight.
- Next morning (or set the clock past midnight): the bar shows "First thing"
  with the task first, plus "Tiny step: ..." when the task has one, and Today
  shows the card at the top. The task is not repeated below.
- Tick it in the bar, on the card, or in the list: it disappears quietly and
  does not come back. Leave one undone past midnight: it is simply gone, no
  message.
- Pick at 00:30: it shows as today's first thing right away.
- Turn the toggle off: the row and the label disappear.
- The main window never opens by itself and no notification appears.

## Get ready line for the next calendar event (13 Dec 2026, branch yapi-v2-get-ready)

Written without a Swift toolchain; the CI build is the first compile.

- Research brief 1.1: set the alarm for the action, not the event, and plan
  backwards with a buffer. With the new setting on, the menu bar window's
  Now/Next card shows one quiet line for the next timed Mac Calendar event
  today that starts within 2 hours: "Get ready for Dentist in 25m" until the
  get-ready point, then "Dentist starts in 6m" until it starts, then nothing.
  Under a minute it reads "Time to get ready for Dentist" or "Dentist starts
  in a moment", never "0m".
- The line sits above or below Next, whichever moment comes first (a tie
  keeps the task first). With no Next it takes the Next spot. When it shows,
  "Nothing timed coming up" is hidden so the two don't disagree.
- Settings, Mac Calendar section (only while Mac Calendar is on): "Show when
  to get ready for my next event" (`yapi.getReady.enabled`, off by default)
  and "Get ready time" (`yapi.getReady.minutes`, 5, 10, 15, 20 or 30, default
  10). The toggle never asks for Calendar access; it reads what
  `MacCalendarService.events(on:)` already allows (Mac Calendar on and access
  granted).
- No colours for urgency, no notifications, no window opens. The menu bar
  icon itself is unchanged.
- Pure rules in `Core/Calendar/GetReadyLogic.swift` (which event, which
  phase, whole minutes rounded down, the wording, above or below Next),
  checked in LogicChecks (`getready:` lines).
- Not done: `MacCalendarService.Event` does not say whether he declined an
  event, so declined events still count. Yapi has no tasks that mirror
  calendar events, so nothing is skipped for that. Google events through
  Composio are not read for this line.

Check on a Mac:
- Build; LogicChecks `getready:` lines pass.
- Settings, Mac Calendar on with access: the new toggle and, once on, the
  Get ready time picker appear. Turning the toggle on never shows a macOS
  Calendar prompt. With Mac Calendar off, neither shows.
- Add a Calendar event starting in about 40 minutes. With 10 minutes set,
  the menu bar window reads "Get ready for <title> in 30m" (updates every 30
  seconds), switches to "<title> starts in 10m" at the get-ready point, and
  disappears once it starts.
- With a timed task due before the get-ready point, the line sits below
  Next; with the task later, above it.
- All-day events, events tomorrow and events more than 2 hours away show
  no line. A long title truncates and the minutes stay readable.
- Hovering the line shows "From your Mac Calendar. Starts at 3:00 PM."
- Light and dark mode: the line is grey like other secondary text, not red.

## 13 Dec 2026: capture shortcut, pet hello, tally wipe, VoiceOver values (branch yapi-v2-fixes-2). NOT Mac-compiled yet

Seven fixes from a read-only review of recent merges.

- **Capture shortcut is never a typing key.** While recording, ⌘ (or ⇧⌘) with a
  letter, digit, punctuation, Tab, Return, Delete, an arrow or another editing
  key is not taken, and neither is ⌥ (or ⇧⌥) with a key that types a character
  or Space. Recording keeps listening and shows "Apps use that one for typing.
  Add another key like ⌃ or ⌥." The rule is `HotkeyShortcut.clashesWithTyping`
  and `HotkeyShortcut.isAcceptable` (LogicChecks `hk2`). AppDelegate uses the
  same rule in `changeHotkey` and at launch, so a stored ⌘V from before this
  fix falls back to the default and is never registered.
- **Recording ends when Yapi stops being the active app**
  (`NSApplication.didResignActiveNotification`): the old shortcut is registered
  again, the same as Esc or Cancel.
- **Menu bar shows the shortcut that is registered**, from
  `AppDelegate.currentHotkey`, refreshed on appear and on `.yapiHotkeyChanged`.
  AppDelegate posts that after launch registration too, so a fallback to the
  default shows the default.
- **Pet hello after a nap is not cut short** by a second visit within the
  0.8 s beat (menu bar and main window together).
- **Delete all data clears the pet's tally and last visit** (it counts the tasks
  that are being deleted). This is his explicit wipe, never time passing; the
  pet still never decays. The pet goes back to calm.
- **Ticking a task during its focus session counts as coming back**, the same as
  End then tick. Raised once, before the cheer is worked out.
- **VoiceOver:** the timeline's time-left bar says "25 minutes left", not "25m
  left"; the focus wedge says "Time's up, keep going if you like" at zero.
- **Backup apply** restarts or stops the app-cue watcher to match a restored
  setting, without a relaunch.

Check on a Mac:
- Settings, Capture shortcut, Change, press ⌘V: nothing is saved, the note
  shows, still listening. Press ⌥E: same. Press ⌃⌥K: saved, the note goes.
- Change, then click another app: recording stops and the old shortcut works.
- After a change the menu bar's Speak row shows the new shortcut at once.
- Leave Yapi alone for the nap time, then open the menu bar with the main
  window open: the pet curls up briefly, then says hello for a few seconds.
- Settings, Delete all data: the tally line in the pet card is gone.
- Start focus on a task and tick it: "came back" on the task goes up by one,
  the same as End then tick.
- VoiceOver on the timeline's current block and on the focus timer at zero.
- Restore a backup with app cues on (Replace) while they are off: cues work
  without relaunch.

## 13 Dec 2026: menu bar visit, folder keys, sessions on delete, undo and focus (branch yapi-v2-fixes-3). NOT Mac-compiled yet

Four fixes from a review. All four were real.

- **Every menu bar open is a visit.** A `.window` style MenuBarExtra can keep
  its view alive between opens, so `.onAppear` may run only the first time;
  welcome back, the pet's hello after a nap and the stale first-thing clear
  then never ran again. The view now also listens for
  `NSWindow.didBecomeKeyNotification` from its own window only (found with
  `HostWindowReader`, a small NSViewRepresentable that only reads the window).
  onAppear and becoming key on the same open count once
  (`MenuBarVisit.isNewOpen`, 2 second debounce). No window is opened or shown.
- **Folder model keys.** Launch backfill gave the default's key to any folder
  named like a default, including his own "Work" made after he removed the
  seeded one, but only at the next launch, and what he had taught that folder
  (stored under "n:work") was stranded once it became "m:work". Now the key is
  given the same way at once (add, rename to a default's free name, launch,
  backup import) by `FolderRules.modelKeyToGive`, never a key another folder
  has, and learned votes move with it. A removed folder's votes were already
  dropped and votes for folders that don't exist are ignored, so nothing
  steers guesses to a missing folder.
- **Views that hold a session let go before Delete all and Replace import.**
  `FocusSessions.releaseActive()` now also posts `.yapiSessionsWillBeDeleted`.
  The Focus summary drops its session (and the flexible timer sheet flag); the
  flexible timer sheet stops reading its session and task, skips its
  record-on-close, and closes.
- **Undo after "I finished X" during focus on X.** The tick ended the running
  session (`endIfFocusing`), and undo only reopened the task. Now undo lets the
  session run on (same start and plan, return count back to before the tick)
  when no other session runs and it still exists (`FocusClock.canResumeAfterUndo`);
  otherwise it stays ended and nothing points at it. A capture never starts or
  ends focus in any other way. Undo of a new task that he later focused on
  leaves the session running with no task (the relation nullifies), as before.

LogicChecks: `fx3`.

Check on a Mac:
- Open the menu bar, close it, change the clock or wait past the welcome back
  gap, open it again: "Welcome back" shows on the second open.
- Wait for the pet's nap, open the menu bar a second time: the pet says hello.
- Open and close the menu bar quickly a few times: no extra hellos, the main
  window never opens.
- Settings, Folders: remove Work, add a folder named Work, teach it by moving a
  task there twice, relaunch: the guess still offers Work for those words.
- Finish a focus session to see its summary, then Settings, Delete all data:
  no crash, the summary is gone. Same with the flexible timer sheet open and
  running, and with Backup, Replace.
- Start "10 min on this" on a task, say "I finished <task>", then Undo last
  capture: the task is open and the focus line is back with its time.

## 13 Dec 2026: a calm message when the saved tasks can't be opened (branch yapi-v2-store-error). NOT Mac-compiled yet

Before, `ModelStore.shared` called `fatalError` when the SwiftData container
could not load. His data stayed safe, but Yapi crashed at launch with nothing
to read.

Now:
- `ModelStore.loadResult` is `.loaded(container)` or `.failed(LoadFailure)`
  (store URL, `localizedDescription`, full description). It is opened once.
  On failure nothing else is tried: the store is never deleted, moved, reset
  or overwritten, and there is no in-memory stand-in he could type into and
  lose. `ModelStore.container` and `ModelStore.failure` read it.
- `AppDelegate.applicationDidFinishLaunching` checks `ModelStore.failure`
  first. On failure it only closes any main window SwiftUI made by itself and
  shows `StoreProblemAlert`, then returns: no hotkey, no Esc monitor, no
  usage tracker, no auto-rest or pet tally, no focus recovery, no habit or cue
  watchers, no backups (not at launch, no hourly timer), no calendar refresh.
- `StoreProblemAlert` (an `NSAlert`, informational style): "Yapi couldn't
  open your saved tasks", that nothing was deleted, and a small selectable
  secondary line with the error text to send. "Show the file" selects the
  store in Finder (`NSWorkspace.activateFileViewerSelecting`) and keeps the
  message up; "Quit" (also Esc) quits. While it shows, Yapi has a Dock icon,
  because there is no menu bar item to get back to it after clicking Finder.
- Scenes: the menu bar item is not inserted on failure
  (`MenuBarExtra(isInserted:)`), and every scene's view sits in `StoreGate`,
  which builds the view only when the store opened (otherwise an empty 1 pt
  view), so no view, query or service it holds is created.
- Other ways in return early on failure: `application(_:open:)` (yapi://
  links), `toggleCapturePanel`, `showCapturePanel`, `openMainWindow`.
  `applicationWillTerminate` does nothing, so the last real quit time used by
  focus recovery is not overwritten.
- `ModelStore.shared` is now a computed property that returns the container
  and keeps a `fatalError` only for the unreachable case (code that runs
  after a successful open). Every caller is behind one of the checks above,
  so no change to the many call sites was needed.
- `StoreFailureLogic` (Foundation only): which path to select in Finder (the
  store file, else the nearest folder above it that exists) and the details
  text (localized description, then the full description when it adds
  something, cut at 800 characters).

LogicChecks: `se`.

Check on a Mac (never on real data without a backup; a separate macOS user
account is easiest):
- Normal launch with a good store: menu bar item, hotkey and everything else
  as before.
- Simulate a damaged store: quit Yapi, copy the whole folder
  `~/Library/Containers/com.yapi.Yapi/Data/Library/Application Support/`
  aside as a backup, then replace `default.store` with a small file that is
  not a database (`printf 'not a database' > default.store`; a zero-byte file
  is not enough, SQLite opens that as a new empty store) and remove
  `default.store-shm` and `default.store-wal` from that folder only (they are
  in the backup). Launch Yapi: one message, no menu bar item, no main window,
  Cmd+Shift+Space does nothing.
- "Show the file": Finder opens with `default.store` selected, the message
  stays. Click the Dock icon: back to the message. Select and copy the
  details line.
- "Quit" (or Esc): Yapi quits. The test file and folder are unchanged.
- `open yapi://capture` while the message shows: nothing opens.
- Put the backup folder back, launch: all tasks are there.

## 13 Dec 2026: the menu bar window keeps to three task lines (branch yapi-v2-compact-menu). NOT Mac-compiled yet

Before, the card could stack the first thing, its tiny step, the focus line,
a get ready line, Next and an any time task, with the evening row (title plus
three tasks) and a separate Welcome back line above it. Worst realistic case:
about 17 rows (More and Undo closed) and up to 7 task or event names.

Now:
- `MenuBarLines.pick` (Foundation only, `Yapi/Core/Ranking/MenuBarLines.swift`)
  takes ids and flags and returns at most three line kinds:
  1. the first that applies: running focus session, timed Now, first thing
     (with its tiny step), any time task;
  2. the first thing, when it is not already line 1 (no tiny step);
  3. the sooner of Get ready and Next (`GetReadyLogic.goesBeforeNext`, a tie
     keeps the task), only one of them.
  A task is named once: focus on the first thing drops the first thing line,
  the focused task or the first thing is never Next as well, and Now and the
  first thing as one task is a single First thing line with time left.
  Any time shows only on line 1, so never beside a first thing line.
  Everything left out is still in Today; nothing is changed or hidden for good.
- `GetReadyLogic.goesBeforeNext(target:nextStart:)`: the same rule from a
  target date; the anchor version calls it.
- Evening row for tomorrow's first thing: below the card, folded to its title
  line (one click on the title shows the three choices, "Not now" stays on
  the title line). Hidden while a focus session runs. While it shows, today's
  first thing line steps aside (`eveningRowShowing`), so a task is named once.
  Then an any time task may take line 1. What the feature stores and when the
  row shows (`FirstThingLogic`) is unchanged.
- Welcome back: no separate line. While `showingReturnCard` is on, the header
  shows "Welcome back" (`Copy.returnTitle`, sun icon, accent) in the date's
  place, with `Copy.menuBarWelcomeBack` as its tooltip. The three things wait
  on the return card in Today, one click on the Today door. Chosen over a
  button because it removes a row, adds no copy and no new way into the main
  window.
- VoiceOver: anchor lines get a "10 min on this" action (only while no
  session runs, like the hover button); the tiny step is inside the first
  thing's element; "Later until tomorrow" now also forgets today's pick, as
  the hover menu already did. The focus line is one element read as "Now,
  intent, 8 minutes left" (`Format.spokenMinutes`, same rounding as the
  visible "8m left"), with "+5 min" and "End session" actions; its bar is
  labelled "Time left" with the spoken minutes as its value, like the anchor
  bar.
- Not done: making the hover-only buttons reachable with Tab. They only exist
  while the pointer is over a line, so that needs a focus state per line and
  is a larger change. The VoiceOver actions cover the same steps.

Worst case after: 11 rows with More and Undo closed (header, three card
lines, a "Nice one" flash, evening title, habit, Speak, Type, doors, footer),
13 with both open; at most three task or event names in the card.

LogicChecks: `mbl`.

Check on a Mac: see the PR "Check on a Mac" list.

## 13 Dec 2026: undo after delete all, evening first thing, came back counted once (branch yapi-v2-fixes-4). NOT Mac-compiled yet

Five fixes from a review. All five were real.

- **Undo last capture after Delete all or Replace import.** `RecentCapture`
  kept its undo (which holds the captured task, and maybe the focus session a
  tick ended) after every task was deleted, so "Undo last capture" stayed in
  the menu bar and pressing it ran `task.reopen()` on a deleted object.
  `FocusSessions.releaseActive()`, which both wipes call first, now clears it
  (`RecentCapture.shared.set(nil)`); the row is drawn from that entry, so it
  goes. `releaseActive` is now `@MainActor` (both callers already are).
- **Today's first thing in the evening.** While the evening row showed,
  `MenuBarLines` dropped today's first thing line, and Any time skips that task,
  so an untimed first thing showed nowhere and the card could look empty. The
  row is folded to its title and names no task, so the reason to hide it is
  gone: the first thing keeps its line. A task is still named once in the
  card. `eveningRowShowing` stays in the input but changes no line, so a check
  can prove that. The `mblEvening*` checks were changed to match (the old ones
  expected the line to step aside).
- **Came back counted twice after Undo.** A tick ended the session and counted
  a return (task count and the pet's tally, which only goes up). Undo let the
  session run on and put the task's count back, then End counted again: the
  task ended at +1 but the tally at +2. Now Undo leaves the count as it is and
  notes the session in `FocusSessions.returnCredit` (`ReturnCredit`, an
  in-memory set, no schema change); End or another tick skips the return for
  it. Cleared by `releaseActive`. A resumed session still running across a
  relaunch is not remembered, so its End would count once more; rare, and the
  tally only ever overcounts by one.
- **Flexible timer session surviving Delete all.** `start()` only inserted the
  session; Delete all deletes in another context and missed it, and autosave
  stored it later. The sheet's `.yapiSessionsWillBeDeleted` handler now deletes
  and saves it in its own context before the wipe, which is right for both
  Delete all (other context) and Replace import (same context).
- **No working capture shortcut.** When neither the saved nor the default
  shortcut could be registered at launch, the menu still showed the saved one.
  `AppDelegate.hotkeyRegistered` and `workingHotkey` now say when none works;
  the Speak row shows no shortcut and Settings shows "None". The launch choice
  is `HotkeyShortcut.pickAtLaunch` (pure). `.yapiHotkeyChanged` is posted in
  every case, and again whenever resume or a failed change alters whether one
  works.

LogicChecks: `fx4`, and the changed `mblEvening*` checks.

Check on a Mac:
- Capture something, then Delete all data (or import with Replace): "Undo last
  capture" is gone.
- Pick today's first thing (untimed), set "Ask from" to the current hour: the
  evening row shows and the First thing line stays in the card, once.
- Start "10 min on this", capture "I finished <task>", Undo, End: the task's
  came back count and the pet's tally each go up by one, not two.
- Open the flexible timer, start it, Delete all data, wait a minute, Export
  everything as JSON: no flexible timer session.
- Hold ⇧⌘Space in another app, save ⌘V as Yapi's shortcut with `defaults`,
  launch: no shortcut on the Speak row, "None" in Settings; Change works.

## 13 Dec 2026: runtime safety pass (branch yapi-v2-runtime-safety, #26). NOT Mac-compiled yet

A read-through for things that compile but stop the app when it runs: every
`#Predicate`, `@Query` and `FetchDescriptor`, force unwraps and `fatalError`,
array subscripts and ranges, `String(format:)` against the strings in
`Copy.swift`, main-thread rules in background callbacks, the Carbon hotkey
and `NSEvent` monitors, UserDefaults casts, `Info.plist` usage strings.
One real risk was found and fixed.

- **Undo of a capture action after that task or habit was deleted.** "I
  finished X", "move X to tomorrow" and "skip Y today" keep an undo that holds
  the task or habit itself, for the capture bar's Undo and the menu bar's
  "Undo last capture" (10 minutes). Delete all and Replace import already
  clear it (#25), but deleting just that task in Today, or that habit in
  Habits, did not: pressing Undo then ran `task.reopen()` or
  `habit.toggle(on:)` on a deleted model, which SwiftData can stop the app
  for. Each undo in `CaptureActions` now first checks
  `CaptureActions.isGone(_:)` (`isDeleted`, or no `modelContext`, the same
  check as `FocusSessions.resumeAfterUndo`) and does nothing for a deleted
  item. Nothing changes for an item that still exists. New tasks a capture
  made were already safe: their undo finds them by id.

Checked and left alone, with the reason:
- Predicates only compare stored properties with captured plain values (Bool,
  Int, UUID, Date, String); no computed properties, string methods,
  relationship counts or force unwraps inside them. Sorts are on stored
  dates and ints (optional dates sort fine).
- The only `fatalError` is `ModelStore.shared`, behind the store check. The
  force unwraps left are each guarded on the line before (`first!` after a
  count check, a constant URL).
- Every `String(format:)` has as many arguments as its format has
  specifiers, and no `%@` gets a number.
- Background callbacks (NSWorkspace, notifications, speech, the hotkey
  handler, timers) all hop to the main queue before touching UI or the store.
  `MainActor.assumeIsolated` is only used on main-queue callbacks. The app
  builds in Swift 5 mode, so there are no implicit isolation checks.
- The Carbon handler is installed once and removed once; `NSEvent` monitors
  are removed only when set. No `as!`, `try!` or `NSKeyedUnarchiver`.
- `Info.plist` has the microphone, speech and full calendar access strings.

Not changed, worth a look on a Mac: Delete all removes the flat models
(folders, habits, journal) with a batch delete in a second context while
Settings shows folders from the main one. If the Folders list misbehaves right
after Delete all, that is the place.

Check on a Mac:
- Capture "I finished <task>", then delete that task in Today (right click,
  Delete), then press "Undo last capture" in the menu bar: no crash, the row
  goes, nothing else changes.
- Same with a habit: capture "skip <habit> today", delete the habit in
  Habits, press "Undo last capture": no crash.

## More agents, skills and merge scripts (13 Dec 2026, branch yapi-v2-agent-kit-2)

- Two read-only reviewer agents written from today's reviews: `integration-reviewer` (bugs between features after a batch of merges; it found 11 real issues across two rounds) and `runtime-safety-reviewer` (crashes CI cannot see).
- Skills: `swiftdata-safety` (rules learned from those bugs) and `merge-train` (serial merges into yapi-v2).
- `scripts/agent/`: the scripts used to update and merge PRs 14 to 26 today. No app code changed.

## 13 Dec 2026: Today opens on Now, fewer repeats above it (branch yapi-v2-calm-today). NOT Mac-compiled yet

A read-only UX review found that on open, Today stacked the welcome back card,
the first thing, today's habits and an uncapped calendar list above the
timeline, with earlier open blocks before the Now line, so what is on now sat
below the fold. Small changes, no redesign, no data or model changes.

- **Opens on Now.** The scroll view sits in a `ScrollViewReader`; the Now line
  has an id and is scrolled to the top on appear (no animation) and when he
  steps back to today (gentle, none with Reduce Motion). Only on today, and
  not while the welcome back card shows, since the card comes first then.
- **Calendar below the river.** "From your calendar" (was "From your Mac
  Calendar"; Google events show there too) now follows the timeline. On today
  ended events are left out, all-day ones stay, three show and the rest fold
  under "and N more" (`TodayLogic.listedEvents`). Free gaps still count every
  event.
- **"Nothing with a time today"** no longer shows when the calendar has a
  timed event today.
- **Welcome back card.** Its tick uses the river's path
  (`TimelineTaskRow.complete(_:context:companion:)`: cancel reminders, pet
  reaction, `complete()` learns the time and counts the tally once). Today
  now ranks the card's tasks from its own open tasks
  (`RankingService.topTasksForReturn(in:)`) and passes them in, so a tick
  anywhere in Today takes a task off the card. While the card shows its tasks
  are left out of Any time, and tasks from earlier days fold into a closed
  "From earlier days" line with no count (`TodayLogic.anyTimeSections`). The
  river and List are unchanged.
- **Pet on return.** `reactToReturn()` shows the greeting ("Oh, you're here.
  Good to see you.") instead of the cheer, and does not cancel a hello that is
  already on its way. At most once per return
  (`CompanionLogic.greetsOnReturn`: not within a nap's length of the last
  hello, kept in memory only). The card no longer shows its own pet face; the
  sidebar pet does.
- **Current block.** The "23m left" digits are hidden from VoiceOver (the bar
  says it). `SectionHeader` titles and the Now line are headings. The folder
  chip is left off river rows when the colour bar shows that folder (kept for
  a folder no longer in his list, which the bar shows in Inbox's colour); the
  bar names the folder on hover and to VoiceOver. The "Guessed N min" part of
  the caption is skipped on the river when the length was stated
  (`TaskItem.captionLine(showingGuess:)`; `methodsCaption` is unchanged for
  List and pebbles).

LogicChecks: new `td` checks for the event list, the Any time split and the
return hello. No existing check changed.

Not changed, worth a look: Someday and Upcoming can still list a task that is
on the welcome back card. Ticking an Any time pebble still does not cancel its
reminders (it never did).

Check on a Mac: see "5. Day and timeline" in `docs/MAC-CHECKS.md`, the lines
marked #28.

## Every tick cancels its reminders (13 Dec 2026, branch yapi-v2-tick-reminders)

- The pebble tick in Today (Any time, Someday, From earlier days) now uses the shared `TimelineTaskRow.complete`, so it cancels the task's reminders like the river and the welcome back card.
- Mark done on the focus summary also cancels reminders. Before, a reminder could still fire for a task ticked in those two places.

## 13 Dec 2026: Today keeps its header and the welcome back card in view (branch yapi-v2-today-fixes). NOT Mac-compiled yet

A read-only review of #28 found five small problems in Today. No data or
model changes.

- **Scroll to Now.** It put the Now line at the very top on every open, so
  the header (day arrows, Back to today, Quick capture), the first thing and
  Today's habits were scrolled away, and pressing the right arrow from
  yesterday moved the header out from under the pointer. The decision is now
  `TodayLogic.scrollTarget`: only on today; never after a day arrow; to the
  Now line only on open, after Back to today or after Continue, and only when
  earlier blocks sit above it and neither the welcome back card nor the first
  thing shows. The Now line lands a quarter of the way down
  (`TodayLogic.nowLineAnchorY`), so with a block or two above it the header
  stays in view.
- **Welcome back card off screen.** The page top has an id. When
  `showingReturnCard` turns on (for example from the menu bar while the window
  is open and scrolled) Today scrolls to the top; when Continue turns it off,
  Today follows the rule above. The card is checked again inside the deferred
  scroll, so a card that arrives meanwhile is not pushed off screen.
- **First thing shown twice.** The card's tasks are ranked from the listed
  tasks, which leave out today's first thing.
- **Ticks forget the first thing.** `TimelineTaskRow.complete` (river,
  welcome back card, pebbles) now calls `FirstThingStore.clearIfPicked`, as the
  menu bar and the first thing card already did.
- **"Nothing with a time today".** It read every timed event, ended ones
  included, while the calendar section hides ended events on today, so the
  line and the section could both be missing. It now uses
  `TodayLogic.noTimedEventsListed`: timed events the section lists (shown or
  folded under "and N more"); all-day events never count.

LogicChecks: new `tf` checks for the scroll rules and the nothing timed line.
No existing check changed.

Worth a look: `clearIfPicked` removes dotted `yapi.firstThing.*` keys, which
`@AppStorage` may not see until the view reloads (the same path the menu bar
already uses). If the first thing card comes back after Undo, that is why.

Check on a Mac: see "5. Day and timeline" in `docs/MAC-CHECKS.md`, the lines
marked #30.

## 13 Dec 2026: pet faces as plain symbols (branch yapi-v2-pet-symbols). NOT Mac-compiled yet

- Ashish left two choices to Claude. The pet's emoji faces broke the no-emoji
  rule for app text, so `PetMood.emoji` is gone. `PetFace` draws `cat.fill`
  with the mood as a small SF Symbol at its top right (`PetMood.badgeSymbol`:
  questionmark, pencil, sparkles, zzz, hand.wave.fill; idle has none). Used
  in the sidebar, the menu bar header and `CompanionPetView`.
- Delete all data keeps clearing the pet tally: "delete all" means everything.
- Mac check: section 8 of MAC-CHECKS.md, last line.

## 13 Dec 2026: the capture parser is now checked (branch yapi-v2-parser-checks)

`RuleBasedParser.swift` imports NaturalLanguage, so `LogicChecks/run.sh` never
compiled it and `parseNow` (dates, part of day, "5pm typed after 6 PM means
tomorrow", title cleaning) was not checked anywhere. `run.sh` now adds it to the
swiftc line only when `uname` is Darwin, and `main.swift` has a `rbp` block under
`#if canImport(NaturalLanguage)`. These checks run only in the macOS CI job; the
Linux job compiles and runs exactly what it did before. NSDataDetector reads
relative dates against the real clock, so the checks fix the hour of the real
today rather than a calendar date.

## 13 Dec 2026: tidy after a strict audit (branch yapi-v2-tidy-audit)

- The Habits list and its VoiceOver label now show the habit's "After I ..."
  anchor (`scheduleLine`), as the Today row already did.
- Removed 26 Copy strings nothing used, and four functions nothing called
  (`getTopTasksForReturn`, `quickParseMany`, `CronSchedule.looksLikeCron`,
  `Habit.isOpen(on:)`). `scripts/copy_lint.py` now fails on an unused Copy string.
- The pet "same behaviour all day" check compared a value with itself; it now
  compares a morning and an evening of the same day.
- This file's list of stubs and the thought check note now match the code.
- Mac check: MAC-CHECKS.md section 13, last VoiceOver line (habit anchor).

<<<<<<< HEAD
## 13 Dec 2026: copy check covers screens too (branch yapi-v2-copy-lint-views)

- `scripts/copy_lint.py` used to read only `Copy.swift`, so a word typed
  straight into a view skipped the tone rules. It now also scans every Swift
  file under `Yapi/` for literals passed to Text, Button, Label, Toggle,
  TextField, Section, help, navigationTitle and accessibility label, hint or
  value. Interpolations are ignored; any letters left mean the text belongs in
  Copy. Today every screen passes. Planting `Text("Great job! \(mood)")` fails
  with two problems, as it should.
- No app code changed, so nothing new to check on a Mac.
=======
## 13 Dec 2026: thought checks show in Journal (branch yapi-v2-journal-thought-checks)

- A saved thought check was never shown anywhere. Journal's Notes tab now has a
  quiet "Thought checks" section under the notes: newest first, at most 30, no
  counts. Each row shows when, the task it was about, the worry, the kinder
  version and the smallest step; empty parts are left out. The section is
  hidden when there are none, and the toolbar search filters it with the notes.
- Read-only. Right click > Delete thought check removes one, the same way a
  journal note is deleted (`modelContext.delete`, then save; nothing holds the
  model afterwards). VoiceOver reads each row as one element, with Delete
  thought check in its actions.
- Mac check: MAC-CHECKS.md section 2, the thought checks line.
>>>>>>> origin/yapi-v2
