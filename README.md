# Yapi · Yet another pal inside

A calm, ADHD-friendly planner for macOS, built with Swift, SwiftUI and SwiftData.
It lives in the menu bar, captures a messy thought in two seconds, and keeps
everything on your Mac.

> **Status (v2 branch):** every pull request into `yapi-v2` is checked by CI:
> `LogicChecks/run.sh` on Linux and macOS, an unsigned Xcode build on macOS 15,
> and a lint for calm UI copy (`scripts/copy_lint.py`). Behaviour that needs a
> real Mac (menus, hotkeys, VoiceOver, notifications) is listed under
> "Check on a Mac" in each PR.

## New in v2

- **Calendar events** from your Mac's calendars show in Week and Month, read only.
- **Folders** with a soft guess while you type; the guess learns from the folder you move a task to.
- **Welcome back** after a gap, with at most three things.
- **Durations** you guess are compared with what a task really took, and later guesses lean on that.
- **Focus in the menu bar:** a running "10 min on this" shows as the Now line.
- **Time-left bar** on the current block of the day.
- **The pet naps** when you are away and says hello when you come back. A done tally only ever goes up.
- **App cues** (opt in): a "When I open Xcode, I'll write one line" plan sends one quiet notification when that app opens.
- **Capture shortcut** can be changed in Settings. Shortcuts that apps use for typing are refused.
- **Tomorrow's first thing** (opt in): pick one task in the evening, it shows first the next day.
- **Get ready line** (opt in): one quiet countdown to the time to get ready for your next timed event.
- **VoiceOver, reduce motion and keyboard** support across the day, focus and menu bar.

To test all of v2 on a Mac in one sitting, follow [`docs/MAC-CHECKS.md`](docs/MAC-CHECKS.md).

Notes for each change are in [`docs/V2-NOTES.md`](docs/V2-NOTES.md). Contributors and coding
agents start with [`CLAUDE.md`](CLAUDE.md).

## Principles

- **Time made visible.** A vertical day with a clear Now line, blocks that grow with duration, a draining focus ring, "25m left" in the menu bar.
- **Capture asks for nothing.** ⌘⇧Space, type or speak, Return. Folder, time and people are guessed as soft chips you can change or ignore.
- **AI never blocks saving.** Rules give chips instantly; on-device AI tidies them in the background.
- **No guilt.** No streaks, no red, no "overdue", no counters of what you missed.
- **Coming back is progress.** After 2+ days away: "Welcome back" and at most three things.
- **One day, not a grid.** No calendar grid anywhere.
- **The pet never decays.** It celebrates hard things and keeps you company in focus sessions.
- **Patterns are opt-in and local.** App name and time only. Delete any time.
- **The journal is a dumb dump.** Record, transcribe on this Mac, play back. No metrics.

## Run it (on a Mac)

Requirements: macOS 14+, **Xcode 16 or later** (the project uses synchronized
folders). Use **Xcode 26+ on macOS 26+** to get the on-device Apple Foundation
Models parser; with older Xcode/macOS it still builds and uses the rule parser.

1. `git clone https://github.com/im45145v/Yapi.git && cd Yapi && git checkout yapi-v2`
2. `open Yapi.xcodeproj`
3. Select the **Yapi** scheme and **My Mac**, then **Product → Build** (⌘B).
4. If signing complains: target **Yapi → Signing & Capabilities → Team**, pick your personal team (or keep "Sign to Run Locally").
5. Run (⌘R). Yapi appears in the menu bar (no Dock icon). Press ⌘⇧Space anywhere (you can change it in Settings).

Permissions are asked only when a feature needs them: Microphone + Speech
Recognition (first time you press the mic), Notifications (Settings → Reminders).
The global hotkey uses Carbon `RegisterEventHotKey`, which needs **no**
Accessibility permission.

## How parsing works

```
keystroke ──► RuleBasedParser (instant, always)  ──► chips
                 NSDataDetector · whole-word folder keywords · NLTagger names
pause/save ─► OnDeviceLLMParser (Apple Foundation Models, macOS 26+)
                 @Generable YapiTaskDraft ─► ParseMerger
                 rules keep explicit dates/durations; model improves title,
                 folder, people, estimate; it may not invent times or people
anything fails ─► rules result is kept, silently
```

- Availability is read live from `SystemLanguageModel.default.availability`
  and explained in Settings (not eligible / Apple Intelligence off / model
  downloading / needs macOS 26 / built without the SDK).
- Settings → "Use on-device AI when available" (on by default).
- No API key, no network. `RemoteLLMParser` is an unused placeholder with no UI.

## Project layout

```
Yapi.xcodeproj          synchronized folder project (new files are picked up automatically)
Yapi/
  App/                  YapiApp (scenes), AppDelegate (hotkey, capture panel), AppState
  Features/
    Capture/            floating capture panel
    MenuBar/            menu bar label + window
    Main/               main window (sidebar: Today, Focus, Journal, Patterns)
    Timeline/           DayTimelineView: one vertical day + Now line
    Return/             welcome-back card (top 3)
    Focus/              solo body-doubling focus session
    Companion/          pet moods (no decay)
    Journal/            record, on-device transcript, playback, search
    Insights/           Patterns: opt-in local usage insights
    Settings/
  Core/
    Models/             SwiftData models (TaskItem, Folder, Person, JournalEntry, FocusSession, UsageSample) + FolderSeed
    Parsing/            TextRules, RuleBasedParser, OnDeviceLLMParser, ParseMerger, ParserService
    Speech/             SpeechService (AVAudioEngine → on-device speech + optional audio file)
    Audio/              JournalAudioPlayer
    Usage/              UsageTracker (opt-in), UsageInsightsEngine (pure)
    Ranking/ Notifications/ Persistence/
  DesignSystem/         Copy.swift (ALL user-facing text), DesignTokens, Components, Format
  Resources/            Assets
LogicChecks/            swiftc-only checks for the pure logic (not in the app target)
docs/V2-NOTES.md        what changed in v2, what's real, what's stubbed
```

## Privacy

Everything is stored with SwiftData in this Mac's Application Support (journal
audio under `Yapi/Journal`). Settings → Your data → export everything as JSON,
or delete everything. Patterns keep app name, start time and length only, are
off until you turn them on, can be paused for an hour, exclude apps you choose,
and clear themselves after 30 days.

Research behind the design: `Yapi/docs/research.md`.
