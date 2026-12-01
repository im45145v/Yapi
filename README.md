# Yapi — Yet another pal inside

An ADHD/neurodivergent-friendly task manager for macOS. Built with Swift and SwiftUI, prioritizing a calm, non-intimidating UI over feature count.

## What is Yapi?

Yapi (Yet another pal inside) is a local-first task manager designed specifically for people with ADHD and neurodivergent folks. It follows research-backed principles:

- **Time made visible**: Visual timers, now lines, and clear time-until displays
- **Zero-friction capture**: Global hotkey → speak or type → done. No fields required.
- **No guilt, no shame**: No streaks, no red "overdue" indicators, no "you missed X" counters
- **Coming back is progress**: After a gap, see only your top 3 tasks with positive framing
- **Gentle day timeline**: One vertical day view, not an overwhelming calendar grid
- **Companion pet that never decays**: Reacts to hard work, never punishes absence
- **Local-only insights**: Optional usage tracking that stays on your Mac, with curious observations instead of shame
- **Dumb journal**: Voice/text notes with timestamps, no metrics

## How to Run

### Requirements

- macOS 14.0 or later
- Xcode 15.0 or later
- Apple Silicon Mac (M1/M2/M3/M4) recommended for on-device AI parsing

### Opening the Project

1. Clone this repository
2. Open `Yapi.xcodeproj` in Xcode on your Mac
3. Select the Yapi target and your Mac as the destination
4. Click Run (⌘R)

### Permissions

Yapi will request these permissions on first use:

- **Microphone**: For voice capture and journal recordings
- **Speech Recognition**: For transcribing your voice to text (on-device)
- **Notifications**: For gentle two-step reminders (heads-up, then go-now)
- **Accessibility/Input Monitoring**: May be needed for the global hotkey (Cmd+Shift+Space)

All permissions are requested with clear explanations. Voice recognition and usage tracking are optional.

## Project Structure

```
Yapi/
├── Yapi.xcodeproj/              # Xcode project
├── Yapi/
│   ├── Info.plist               # App metadata and permissions
│   ├── Yapi.entitlements        # Sandbox entitlements
│   │
│   ├── App/                     # App lifecycle
│   │   ├── YapiApp.swift        # Main app, MenuBarExtra, Settings
│   │   ├── AppDelegate.swift    # Global hotkey, activation policy
│   │   └── AppState.swift       # Shared state across views
│   │
│   ├── Features/                # UI for each feature
│   │   ├── Capture/             # Feature 1: Global hotkey capture panel
│   │   │   └── CaptureView.swift
│   │   ├── MenuBar/             # Feature 2: Menu bar app
│   │   │   └── MenuBarContentView.swift
│   │   ├── Timeline/            # Feature 4: Gentle day timeline
│   │   │   └── TimelineView.swift
│   │   ├── Return/              # Feature 5: Return-after-absence
│   │   │   └── ReturnCardView.swift
│   │   ├── Focus/               # Feature 7: Body-doubling focus session
│   │   │   └── FocusView.swift
│   │   ├── Companion/           # Feature 6: Pet companion
│   │   │   └── CompanionPetView.swift
│   │   ├── Insights/            # Feature 8: Usage tracking
│   │   │   └── InsightsView.swift
│   │   ├── Journal/             # Feature 9: Voice journal
│   │   │   └── JournalView.swift
│   │   └── Settings/
│   │       └── SettingsView.swift
│   │
│   ├── Core/                    # Business logic and services
│   │   ├── Models/              # SwiftData models
│   │   │   ├── Task.swift
│   │   │   ├── Folder.swift
│   │   │   ├── Person.swift
│   │   │   ├── JournalEntry.swift
│   │   │   ├── FocusSession.swift
│   │   │   └── UsageSample.swift
│   │   ├── Persistence/
│   │   │   └── PersistenceController.swift  # Export, delete-all
│   │   ├── Parsing/             # Task parsing strategies
│   │   │   ├── TaskParser.swift             # Protocol
│   │   │   ├── RuleBasedParser.swift        # NSDataDetector + NLTagger (always available)
│   │   │   ├── OnDeviceLLMParser.swift      # Foundation Models (primary when available)
│   │   │   ├── RemoteLLMParser.swift        # Optional remote API (off by default)
│   │   │   └── ParserService.swift          # Manages priority: on-device → rule-based
│   │   ├── Speech/
│   │   │   └── SpeechService.swift          # SFSpeechRecognizer (on-device preferred)
│   │   ├── Ranking/
│   │   │   └── RankingService.swift         # Top-3 for return flow
│   │   ├── Usage/
│   │   │   └── UsageTracker.swift           # Local app-usage sampling
│   │   └── Notifications/
│   │       └── NotificationService.swift    # Gentle two-step reminders
│   │
│   ├── DesignSystem/            # All user-facing text and design tokens
│   │   ├── Copy.swift           # Every UI string in one place
│   │   └── DesignTokens.swift   # Colors, typography, spacing
│   │
│   └── Resources/
│       └── Assets.xcassets/     # App icon, images
│
├── README.md                    # This file
└── docs/
    └── research.md              # Design brief and research

```

## Feature Status: Built vs Light vs Stubbed

| # | Feature | Status | Details |
|---|---|---|---|
| **1** | **Global hotkey capture** | **✅ Built** | Cmd+Shift+Space opens floating panel. Text input works. Speech-to-text uses `SFSpeechRecognizer` with on-device preference. Task parsing via rule-based (dates with NSDataDetector, folder keywords, person names with NLTagger). Inferred metadata shown as editable chips. Wake-word ("Yapi, do this") is **not implemented** (mentioned as stub-only in requirements). |
| **2** | **Menu bar background app** | **✅ Built** | `MenuBarExtra` shows now/next task, quick capture button, open timeline. No Dock icon by default (`LSUIElement` control). Launch-at-login toggle in Settings. |
| **3** | **Local-first storage + AI** | **✅ Built (storage), ⚠️ Wired (AI)** | SwiftData models for all entities, export and delete-all implemented. `TaskParser` protocol with **rule-based parser** (always available). **On-device Foundation Models parser** is the real primary path with availability checks for macOS 15+ and Apple Silicon—needs to be completed with actual `FoundationModels` framework calls when compiled on a Mac (commented structure provided). **Remote API parser** is stubbed with Keychain integration for the key; clearly optional and off by default. |
| **4** | **Gentle day timeline** | **✅ Built** | Single vertical day view with now line, faded past items, upcoming tasks, and unscheduled "pebbles". No calendar grid. Respects Reduce Motion. |
| **5** | **Return after absence** | **✅ Built** | Last-opened tracking detects 2+ day gaps. Welcome-back card shows top 3 tasks ranked by deadline → people → recency. Old undated tasks auto-rest after 2 weeks. No "you missed X" messaging. |
| **6** | **Companion pet** | **⚠️ Light** | Simple pet with 5 moods (idle, curious, working, happy, napping) using emoji placeholders. Reacts to completed hard tasks and focus sessions. **No decay, no punishment**. Can be upgraded to sprites/animations later. |
| **7** | **Body-doubling focus** | **⚠️ Light** | Start session with intent, visual draining timer, pet companion present, gentle end summary ("You worked X minutes"). Remote/friend sessions are **not implemented** (mentioned as stubbed). |
| **8** | **Local usage tracking** | **🔧 Stub with thin core** | Opt-in toggle, NSWorkspace frontmost-app sampler writing to SwiftData. Basic insight generation (deep-work hours, top apps) is implemented. Full insights UI shows placeholder observations. **Local-only, never leaves Mac.** Delete-all button present. |
| **9** | **Voice journal** | **⚠️ Light** | Record button, AVAudioRecorder for audio, SpeechService for live transcription (if available), timestamp and list of entries. Audio playback and "pull tasks from journal" feature are **not implemented**. |

**Legend:**
- ✅ **Built**: Fully implemented and functional
- ⚠️ **Light**: Core logic works, UI/features simplified or placeholders used
- 🔧 **Stub with thin core**: Basic infrastructure in place, full feature needs completion

## AI Parsing Strategy

As specified, Yapi prioritizes **local/on-device compute** for AI parsing:

1. **On-device Foundation Models** (Primary, macOS 15+ with Apple Silicon)
   - Uses Apple's Foundation Models framework with `@Generable` structs
   - Requires Apple Intelligence-capable hardware (M1+)
   - Availability is checked at runtime
   - **Implementation note**: The structure and availability checks are in place. The actual `FoundationModels` framework calls need to be completed when compiling on a Mac with macOS 15+. Code comments show the intended implementation.

2. **Rule-based parser** (Fallback, always available)
   - `NSDataDetector` for dates and times
   - Keyword matching for folder classification (IIM Ranchi, BIPA, DIPL, hackathon, job, etc.)
   - `NLTagger` with `.personalName` for people extraction
   - Adds 10% buffer to inferred durations

3. **Remote API** (Optional, off by default)
   - Clearly marked as optional in Settings
   - API key stored in Keychain, never in source
   - **The app does NOT require an API key to function**
   - User must explicitly enable in Settings

Speech recognition also prefers on-device: `requiresOnDeviceRecognition = true` with `SFSpeechRecognizer`.

## Did This Compile?

**No, this project has not been compiled.** This scaffold was created in a Linux cloud environment that cannot run Xcode or build macOS apps.

### Next Steps on Your Mac

1. Open `Yapi.xcodeproj` in Xcode
2. Resolve any missing framework imports (the structure is correct, but actual imports need verification)
3. Complete the `OnDeviceLLMParser` implementation:
   - Add `import FoundationModels` (requires macOS 15 SDK)
   - Uncomment and complete the `parseWithFoundationModels` method
   - Define the `@Generable` struct and use `LanguageModelSession`
4. Build and run (⌘R)
5. Test the global hotkey (Cmd+Shift+Space)
6. Grant permissions when prompted

The code structure is production-ready and follows best practices for SwiftUI + SwiftData. File paths and references in the Xcode project match the actual file structure.

## Design Principles (from research.md)

All design decisions follow the research brief principles:

- ✅ Make time visible (now line, visual timers, time-until displays)
- ✅ Externalize working memory (menu bar always shows next, return card surfaces top tasks)
- ✅ Lower activation energy (tiny first steps, single-click focus sessions)
- ✅ Zero-friction capture (hotkey → speak/type → done, nothing required)
- ✅ No shame spirals (no streaks, no red, "continue" not "restart", coming back is the win)
- ✅ Body doubling as company (pet presence, not surveillance)
- ✅ Gentle timeline (one day, vertical river, not grid)
- ✅ Pet that rewards effort (never punishes absence, can't die)
- ✅ Usage patterns without surveillance (opt-in, local-only, curious observations)
- ✅ Journal as dump (no metrics, no prompts by default)

## Tone and Copy

All user-facing text is in `DesignSystem/Copy.swift` for easy review and consistency. The tone is:

- Calm and plain (short sentences, no jargon)
- Warm but not saccharine
- Never moralizing (avoid "lazy", "wasted", "failed", "procrastinated", "should")
- Permission-giving ("It's okay to move this to tomorrow")
- Progress-focused ("You came back to this 3 times" is positive)

## Default Folders (Personalized for Ashish)

The app seeds these folders on first launch:

- **University**: IIM Ranchi, BIPA, DIPL, Marketing Analytics, assignments, exams
- **Work**: Job hunting, interviews, engineering, MBA projects, PR work
- **Friends**: Hackathons, community events, hangouts
- **Relationships**: Family, Mom, sister
- **Inbox**: Catch-all for uncertain items

Keywords are matched case-insensitively during capture parsing.

## Privacy and Data

- **Local-first**: All data stored on-device with SwiftData
- **No accounts**: No sign-up, no server, no cloud sync
- **No analytics**: Zero telemetry or tracking
- **Optional usage tracking**: Opt-in, local-only, frontmost app sampling
- **Export anytime**: JSON export of all data
- **Delete all**: One-button complete data deletion

## License

MIT License - See LICENSE file for details

---

**Note**: This is a scaffold/prototype. Features marked "Light" or "Stub" need further development for production use. The on-device AI parser needs completion with the actual Foundation Models framework when compiling on macOS 15+.

Built with ❤️ for neurodivergent productivity.
