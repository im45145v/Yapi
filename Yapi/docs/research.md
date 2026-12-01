# NeuroTask: research and design brief

Prepared 1 Dec 2026 (IST) for Ashish Malla. This is research and design guidance only. No code was written and no repo was created.

How to read the evidence: most ADHD productivity techniques (body doubling, brain dumps, visual timelines, no-streak design) come from lived experience and practitioners, not controlled trials. Where a source says the evidence is thin, this doc says so too. Quotes are only used where the wording was checked against the source. Everything else is paraphrased.

---

## 1. Findings that should drive the product

### 1.1 Time blindness, so make time visible
- Stanford's Center for Teaching and Learning defines time blindness as trouble estimating how long things take, keeping to schedules, running late, and losing track of time in hyperfocus. Its main advice is to externalize time: clocks in your line of sight, visual timers that show time as a shrinking wedge, and labelled alarms for transitions, layered across more than one channel. https://ctl.stanford.edu/managing-time-blindness
- UW Disability Resources makes the case for analog-style displays: you can see how much time is left without doing math, and checking a phone pulls you into distractions. https://www.washington.edu/drs/improving-time-awareness/
- An occupational therapist's guide says to set the alarm for the action, not the event ("leave for dentist" at 2:20 rather than "dentist" at 3), use a warning alarm plus a go-now alarm, plan backwards from the leave time, add buffer, and log how long things really take. https://mobileoccupationaltherapist.co.uk/blog/time-blindness-and-adhd-practical-ways-to-keep-track-of-time/
- Brilla Counseling: an alarm should replace a decision, not create one, and buffers allow for a known estimation error. https://www.brillacounseling.com/blog/adhd-time-blindness
- CHADD's article on time blindness at work lists visual timers, visual schedules and time blocking. https://www.chadd.org/wp-content/uploads/2024/01/ATTN_02_2024-Time-Unbound-Managing-Time-Blindness-at-Work.pdf
- Research context: a summary article cites a 2024 meta-analysis (Metcalfe, McFeaters & Voyer) that found a moderate-to-large time-perception deficit in ADHD, linked to working memory. https://www.getwhit.com/blog/object-permanence-adhd/

**App implications**
- The timeline has a clear, always-visible "now" line. The time left in the current block shows as a draining arc or bar, not as digits only.
- The menu bar shows the next anchor ("Leave for class in 25m"), not a list.
- Reminders are worded as actions ("Pack bag, walk to PT-2-4"). They come in two steps: a soft heads-up, then a go-now.
- Inferred times get an automatic buffer. The app can quietly learn how long things really take (local only) and suggest durations later.

### 1.2 Externalized working memory and "object permanence"
- Russell Barkley's fact sheet: people with executive function deficits do best when information is externalized and placed at the point of performance, the place and moment where the action has to happen. His wording, checked: "To 'externalize' information is to make it physical outside of the individual." He also says nagging people to try harder doesn't work. https://www.russellbarkley.org/factsheets/ADHD%5FEF%5Fand%5FSR.pdf
- "Object permanence" in ADHD isn't literal (it isn't a symptom). It describes things leaving your attention once they leave your sight. Time-based prospective memory (remembering at 4 PM with no cue) is more impaired than cue-based memory. https://www.getwhit.com/blog/object-permanence-adhd/
- CHADD on executive functioning makes the same externalizing point. https://chadd.org/wp-content/uploads/2018/06/ATTN_08_14_ExecutiveFunctioning.pdf
- ADDA talk "Out of Your Head" (Cheryl Chase): move information out of your head into the world, where you can see it and act on it. https://add.org/wp-content/uploads/2025/10/O20TRANSCRIPTCherylChaseTADD25.pdf

**App implications**
- The menu bar item is the point-of-performance cue: a glanceable current or next task, always there.
- Tasks should never vanish into a folder you have to remember to open. The timeline and the return screen bring them back.
- Turn time-based intentions into cue-based ones where possible (for example "when you open Xcode", or "after the BIPA class block").

### 1.3 Interest-based nervous system, task initiation, activation energy
- William Dodson (ADDA course): people with ADHD engage through Interest, Challenge, Novelty, Urgency and Passion, not through importance, rewards and consequences. Checked wording: "The importance of an undone task does not help getting started on it; it is only a nag." https://add.org/course/developing-an-owners-manual-for-your-adhd-mind-part-1-with-william-w-dodson-m-d-lf-apa/
- Dodson in ADDitude's "How the ADHD Brain Works": the defining trait is inconsistent attention, not missing attention. You get "in the zone" through interest, challenge, novelty or urgency. https://www.additudemag.com/wp-content/uploads/2021/11/How-the-ADHD-Brain-Works.pdf
- "Activation energy" is a metaphor, not a diagnosis. Starting can cost far more than continuing. The cost comes from choosing a first step, switching away from what you're doing, uncertainty, and competing interests. Caring a lot can raise the cost through fear and perfectionism. https://sensoryoverload.info/adhd/adhd-activation-energy/

**App implications**
- Every task gets an optional tiny first step ("open the doc", "write one line"). The return screen and focus mode offer this step, not the whole task.
- Don't lean on priority flags as the motivator. Offer novelty and challenge instead: a fresh look for the timeline, the pet's curiosity, an optional "beat the timer" framing.
- Make "start a 10-minute session on this" a single click from anywhere.

### 1.4 Low-friction capture, processed later
- ADHD Wiki's capture inbox page (evidence rated "unclear, not directly tested"): keep capturing and sorting as separate steps. Capture should have zero friction: messy, incomplete phrases, no deciding where things go. Process in a batch when you have energy. Complex folder and tag systems add friction to starting. A capture tool should be ready the moment you reach for it and stay in sight. It cites Chiu & Gilbert (2024) on how the physical effort of setting reminders affects offloading, and Hu, Luo & Fleming (2019) on cognitive offloading. https://adhdwiki.org/en/strategies/capture-inbox/
- Similar guidance: one capture point, under ten seconds, review later. https://www.romiadhd.com/blog/adhd-idea-overwhelm-capture-system and https://smarter.day/en/blog/adhd-inbox-how-to-make-it-actually-work

**App implications (feature 1)**
- Hotkey → a small floating panel → speak or type → Enter. Nothing is required: no folder, date or priority. AI parsing happens after capture, so it never blocks saving.
- Inferred fields (time, folder, people) show as soft chips the user can correct in one click, or ignore. If parsing is unsure, the item goes to the Inbox, not to a wrong folder.
- One capture point only. Don't add a second capture surface in v1.

### 1.5 Shame spirals, all-or-nothing thinking, returning without guilt
- A 2026 arXiv study analysed 5,379 r/ADHD posts (Liu, Cao, Lee, Shanbhag, Ma, Lukoff). Key findings:
  - Tools often demanded the very self-regulation they were meant to support.
  - Lost time and broken-down tools left people with guilt and self-blame.
  - Novelty faded, and upkeep competed with the actual work.
  - Progress feedback such as focus timers and streaks could feel like evidence of wasted time.
  - The authors suggest showing recovery as progress (noticing a distraction sooner and coming back) and offering a manageable next action.
  https://arxiv.org/abs/2610.12629
- Ascend blog: the missed day isn't the damage. The damage is avoiding the app because it would show the red X. "Continue" is a different verb from "restart." On return, don't catch up or read every missed item; do the smallest next action. https://ascendapp.cc/blog/the-adhd-shame-spiral/
- Ebbi: streaks plus loss aversion (Kahneman & Tversky) can feed a shame and avoidance cycle. It is honest that no study has directly compared streaks with cumulative progress for ADHD retention. https://ebbi.app/research/cumulative-progress/
- Nudge treats coming back after a gap as the win worth celebrating. https://nudge-adhd.com/
- Dodson's work on rejection sensitive dysphoria (ADDitude): intense emotional pain in response to perceived criticism or failure. This is why app copy that reads as judgment matters so much. https://www.additudemag.com/rejection-sensitive-dysphoria-adhd-emotional-dysregulation/

**App implications (feature 5)**
- No streaks, no overdue red, no "X missed" counts anywhere.
- After a gap (for example more than 2 days without opening), the next open shows a calm "Welcome back" card with at most 3 tasks. They're ranked by real deadlines first, then people waiting on you, then what you touched most recently. Everything else is quietly kept and out of sight.
- Old undated tasks drift to a "Resting" shelf automatically. Nothing is deleted, and nothing is labelled overdue.
- Count total completions and returns as cumulative progress that never resets.

### 1.6 Body doubling
- Cleveland Clinic: working on a task while someone else is present acts as an anchor for focus and accountability. https://health.clevelandclinic.org/body-doubling-for-adhd
- Medical News Today: there are no controlled experiments. The evidence is anecdotal, and one possible mechanism is that company makes boring tasks more rewarding. https://www.medicalnewstoday.com/articles/body-doubling-adhd
- ASSETS 2025 EEG study (N=26): no statistically significant differences between working with a body double and working alone. It found no consistent harm and some promising trends for unmedicated ADHD participants. The authors call body doubling "safe" and worth more study. https://dl.acm.org/doi/full/10.1145/3663547.3759743
- Inchli: plausible mechanisms are social facilitation, external structure and light accountability, fitting Barkley's point-of-performance idea. Treat it as a hypothesis, not established practice. https://inchli.com/research/neurodiversity/adhd-ideas-with-thin-evidence/

**App implications (feature 7)**
- Make it optional and frame it as company, not surveillance: the pet or a quiet "someone working alongside you" presence, a soft visual timer, and an opening line of intent ("I'm going to…").
- Ending early is fine. Show "You worked 12 minutes," never "You quit."
- Later: optional sessions with a friend over a link. Out of scope for v1.

### 1.7 Calendar grids vs a gentle day timeline
- Tiimo (a 2024 Apple Design Award finalist for Inclusivity) writes that people often open planning tools already overwhelmed. It says busy layouts and jarring transitions can make the brain freeze, and that flexible, low-stimulation themes matter. https://www.tiimoapp.com/resource-hub/sensory-design-neurodivergent-accessibility
- Design breakdowns of Tiimo describe a vertical chronological timeline with colour-coded blocks, icons, a "now" indicator and greyed-out past items, which means less visual competition than a dense grid. https://gummble.com/blog/adhd-app-ui-design-examples
- CSCW 2025 research looks at how calendar app designs shape how people perceive time and manage boundaries. https://dl.acm.org/doi/full/10.1145/3715070.3749269

**App implications (feature 4)**
- Show one day, as a vertical river: past blocks softly faded, a glowing now line, and the next 2 or 3 items in focus. No week grid by default.
- Unscheduled tasks float beside the river as pebbles you can drag in. No hour lines for empty time; gaps show as breathing room.
- Missed blocks fade like past ones. They never turn red.
- Use reduced motion, low saturation and respect the system accessibility settings.

### 1.8 Companion pet that rewards effort, never punishes
- Finch (a self-care pet): tiny goals give the bird energy, and missing goals carries no penalty. Its reviewer says the immediate reward and no-penalty design suit ADHD adults on low days, but notes it has no task breakdown or focus tools. https://www.tryfoco.com/finch-app-review/
- A comparison of Habitica (which uses penalties, such as losing health for missed dailies) and Finch on missed days: https://noodl.prepshotz.com/blog/habitica-vs-finch-adhd/
- Several reviews report that Finch's pet can't die. I couldn't open Finch's FAQ to confirm this, so treat it as reported, not verified.

**App implications (feature 6)**
- The pet reacts to effort, weighted toward tasks you mark as hard or that took several returns. It doesn't react to raw counts.
- The pet never gets sick, sad or dies from neglect. If you're away, it naps and is happy to see you.
- Add surprise and novelty (new small behaviours over time) to feed the interest-based nervous system.
- Ashish has built a Tamagotchi-style pet before, so that logic can be reused, minus any decay mechanics.

### 1.9 Usage-pattern awareness without surveillance or shame
- A study of screen-time apps found that consumers are happy to monitor their use but unlikely to reduce it. https://www.journals.uchicago.edu/doi/full/10.1086/714365
- Digital overload warnings and "the right amount of shame" (HCI International): https://dl.acm.org/doi/10.1007/978-3-030-49065-2_9
- Research on designing data visualisations for self-compassion in personal informatics (IMWUT): https://dl.acm.org/doi/10.1145/3631448
- "Non-judgmental Interfaces: a new design space for personal informatics" (DIS 2024 companion): https://dl.acm.org/doi/fullHtml/10.1145/3656156.3663706
- The r/ADHD study found that people defined success as noticing distraction sooner and returning. https://arxiv.org/abs/2610.12629

**App implications (feature 8)**
- Off by default and local only, with a clear "nothing leaves this Mac" note. Track only which app is in front and for how long. No window titles in v1.
- Present patterns as curious observations ("Afternoons after 3 tend to be your deep-work window"). No scores, targets, red bars or "wasted" labels.
- Show recoveries ("came back to the task 4 times") as a positive signal.
- Delete-all is one button.

### 1.10 Voice journal as a dump, not a metric
- APA podcast with James Pennebaker on expressive writing: putting stressful experiences into words can help. https://www.apa.org/news/podcasts/speaking-of-psychology/expressive-writing/
- A meta-analysis found expressive writing has a delayed but durable effect on depression, anxiety and stress, with small effects. https://pubmed.ncbi.nlm.nih.gov/36536513/
- NPR Life Kit on journaling includes voice memos as a valid format. https://www.npr.org/2020/06/11/875054593/not-sure-what-youre-feeling-journaling-can-help

**App implications (feature 9)**
- Make it dumb on purpose: press, talk, stop. Save the audio and transcript with a timestamp.
- No word counts, streaks, mood scores or prompts by default.
- Offer an optional "pull tasks out of this" button that sends lines to the capture inbox. Never do it automatically.

---

## 2. Name options
| Name | Why |
|---|---|
| **NeuroTask** | Clear and searchable, but clinical and task-heavy. Fine as the repo or codename. |
| **Tidely** (recommended) | Days come in like tides: you drift away and come back, and nothing is lost. It fits the river timeline and the return flow. |
| **Lull** | Calm and short. It promises a quieter head, not more output. |
| **Hearth** | A warm place to come back to. It suits the pet and the welcome-back idea. |

Recommendation: use **Tidely** as the product name and keep `NeuroTask` as the internal or repo name if he prefers. Check App Store and trademark conflicts before committing.

## 3. Proposed SwiftUI macOS folder structure (scaffold)
```
NeuroTask/
├── NeuroTask.xcodeproj  (or Package.swift + app target)
├── App/
│   ├── NeuroTaskApp.swift          # @main, MenuBarExtra + Settings + Window scenes
│   ├── AppDelegate.swift           # LSUIElement/activation policy, hotkey registration
│   └── AppState.swift
├── Features/
│   ├── Capture/                    # floating panel, text field, mic button, chips
│   ├── MenuBar/                    # status item content: now/next, quick actions
│   ├── Timeline/                   # day river, now line, pebbles, drag-to-schedule
│   ├── Inbox/                      # unprocessed captures, batch triage
│   ├── Return/                     # welcome-back card, top-3 ranking
│   ├── Focus/                      # body-doubling session, visual timer
│   ├── Companion/                  # pet model, reactions, sprites/animations
│   ├── Insights/                   # local usage patterns (opt-in)
│   ├── Journal/                    # voice notes list + recorder
│   └── Settings/                   # hotkey recorder, AI provider, privacy toggles
├── Core/
│   ├── Models/                     # Task, Folder, Person, JournalEntry, FocusSession, UsageSample (SwiftData @Model)
│   ├── Persistence/                # ModelContainer setup, migrations, export/delete-all
│   ├── Parsing/
│   │   ├── TaskParser.swift        # protocol
│   │   ├── RuleBasedParser.swift   # NSDataDetector dates + keyword folders + NLTagger names
│   │   ├── OnDeviceLLMParser.swift # Foundation Models (when available)
│   │   └── RemoteLLMParser.swift   # optional API, key in Keychain
│   ├── Speech/                     # SpeechAnalyzer / SFSpeechRecognizer wrapper
│   ├── Hotkey/                     # KeyboardShortcuts or HotKey wrapper
│   ├── Ranking/                    # return-after-absence + "next up" scoring
│   ├── Usage/                      # NSWorkspace app-activation sampler (opt-in)
│   └── Notifications/              # gentle two-step reminders (UNUserNotificationCenter)
├── DesignSystem/                   # colours, type, materials, motion tokens, copy strings
│   └── Copy.swift                  # all user-facing strings in one place for tone review
├── Resources/                      # Assets.xcassets, pet sprites, sounds, Localizable
├── Tests/                          # parser tests (Ashish-specific examples), ranking tests
└── docs/                           # research.md, tone guide, roadmap
```

## 4. First scaffold: build vs stub
| # | Feature | Recommendation |
|---|---|---|
| 1 | Hotkey capture → structured task | **Build.** Global hotkey, floating panel, text capture, saves instantly. Rule-based parse: dates and times via NSDataDetector, folders by keyword (IIM, class, BIPA, DIPL, assignment → University; interview, PR, resume, job → Work; hackathon, community → Friends; Mom, sister, family → Relationships), and person names via NLTagger highlighted as chips. Voice dictation via the Speech framework is real if feasible, otherwise a working button with a clear "coming soon" state. |
| 2 | Menu bar background app | **Build.** MenuBarExtra with a now/next task, a quick-capture button and "open timeline". No Dock icon by default. |
| 3 | Local-first storage + AI | **Build** SwiftData storage, export and delete-all. **Build** the `TaskParser` protocol and the rule-based parser. **Stub, but wired:** on-device Foundation Models parser (behind an availability check) and the remote API parser (key field in Settings saved to Keychain, call not implemented or behind a flag). |
| 4 | Gentle day timeline | **Build.** Single-day vertical river, now line, faded past, floating unscheduled pebbles, drag to schedule. Week view is out of scope. |
| 5 | Return after absence | **Build.** Last-opened tracking, a gap threshold, the welcome-back card with the top 3, and auto-resting of stale undated tasks. |
| 6 | Companion pet | **Light build.** A static or simple animated pet with 3 or 4 states (idle, happy, napping, cheering) that reacts when a task marked hard is completed. No decay. Sprites can be placeholders. |
| 7 | Body-doubling focus | **Light build.** Start a session on a task, visual draining timer, pet present, gentle end summary. Friend or remote sessions are stubbed. |
| 8 | Local usage tracking | **Stub with a thin real core.** Opt-in toggle plus an NSWorkspace frontmost-app sampler writing to the local store. The insights screen shows placeholder copy or one simple "time by app today" card. |
| 9 | Voice journal | **Light build.** Record, save audio and timestamp, list entries. Transcription only if the Speech wrapper from #1 exists, otherwise stubbed. |

## 5. Tone and copy principles
1. No streaks, no "you missed X", no overdue counts, no red. Past items fade; they aren't marked failed.
2. Continue, never restart: "Welcome back. Here's what matters most right now."
3. Count effort and returns, never deficits: "You came back to this 3 times" is a win.
4. Offer one small next step, not the whole pile ("Just open the doc?").
5. Never require anything at capture time. Every inferred field is a suggestion.
6. Name the action, not the event ("Leave for PT-2-4 now").
7. Make permission explicit: "It's okay to move this to tomorrow," "Ending early still counts."
8. No moralising words: avoid "lazy", "wasted", "failed", "behind", "procrastinated", "should".
9. Keep it calm and plain: short sentences, warm but not saccharine, emoji sparing. The pet carries the playfulness.
10. Privacy in plain words: "Stays on this Mac."
11. Notifications are few and dismissable, and "snooze" never means guilt. Quiet hours by default.
12. Visual tone: soft materials, generous spacing, gentle motion that respects Reduce Motion, low-stimulation colour, one accent colour.

## 6. macOS APIs likely involved (suggestions only)
- **Global hotkey:** `sindresorhus/KeyboardShortcuts` (sandbox and App Store friendly, includes a recorder UI) https://github.com/sindresorhus/KeyboardShortcuts , or `soffes/HotKey` (wraps Carbon `RegisterEventHotKey`).
- **Menu bar:** SwiftUI `MenuBarExtra` (macOS 13+), or AppKit `NSStatusItem` for more control. `LSUIElement` / `NSApp.setActivationPolicy(.accessory)` for no Dock icon. Floating capture via an `NSPanel` (non-activating, floating level).
- **Speech:** `SpeechAnalyzer` + `SpeechTranscriber` (macOS 26, on device, models installed via `AssetInventory`) https://developer.apple.com/videos/play/wwdc2025/277/ , https://developer.apple.com/documentation/speech/speechtranscriber ; `SFSpeechRecognizer` with `requiresOnDeviceRecognition` as the fallback for older macOS. `AVAudioEngine` / `AVAudioRecorder` for the journal.
- **Local AI:** Foundation Models framework, `@Generable` structs with `LanguageModelSession`. Check `SystemLanguageModel.default.availability` first, because it needs Apple Intelligence hardware and a supported region. https://developer.apple.com/documentation/foundationmodels/generating-swift-data-structures-with-guided-generation
- **Rule-based parsing:** `NSDataDetector` (dates), `NaturalLanguage` `NLTagger` with `.nameType` / `.personalName` (people) https://developer.apple.com/documentation/naturallanguage/nltagscheme/nametype , and optionally Contacts to match known names.
- **Storage:** SwiftData (`@Model`, `ModelContainer`), Keychain (Security framework) for API keys.
- **Reminders:** `UserNotifications`. Optionally EventKit to read-only overlay real calendar events on the river.
- **Usage tracking:** `NSWorkspace.shared.notificationCenter` with `didActivateApplicationNotification` (frontmost app only; no Accessibility or Screen Recording permission needed for this level).
- **Launch at login:** `SMAppService.mainApp`.
- **Remote AI (optional):** `URLSession` to whichever provider. Send only the captured text, never usage or journal data.

## 7. Personalisation for Ashish
- Default folders: University (IIM Ranchi: classes like BIPA, DIPL, Luxury Marketing, Marketing Analytics; submissions, exams), Work (job hunting, interviews, engineering and PR work, MBA projects), Friends (hackathons, community, PromptWars-style events), Relationships (Mom, sister, family).
- Seed the parser with these keywords and let corrections teach it locally.
- His Tamagotchi experience can go straight into the Companion feature, without decay or death mechanics.
