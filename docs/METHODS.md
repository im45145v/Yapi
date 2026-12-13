# Evidence-Informed Methods in Yapi

Yapi incorporates several evidence-based techniques from psychology and behavioral science research. These are **helpful habits, not medical treatment**. They're designed to support executive function and time management in a gentle, non-judgmental way.

## Important Notes

- **Not medical treatment**: These features are based on research but are tools for personal organization, not therapy or clinical intervention.
- **All optional**: Every method can be used independently or not at all.
- **No shame design**: No streaks, no red text, no "overdue" labels. Missing a step changes nothing.
- **Local-first**: Everything stays on your Mac. No data leaves your device.

## 1. Implementation Intentions (Gollwitzer)

**Research**: Peter Gollwitzer's work shows that specific "if-then" plans significantly improve follow-through.

**In Yapi**: Optional "When ___, I'll ___" field on tasks.
- Right-click a task > Helpful methods > Plan When / I'll...
- Shown as a quiet line under the task in List and Today
- Example: "When I open my laptop, I'll start by reading one paragraph"
- Helps bridge the gap between intention and action

**Reference**: Gollwitzer, P. M. (1999). Implementation intentions: Strong effects of simple plans. *American Psychologist*, 54(7), 493-503.

## 2. Behavioral Activation: Tiny Next Step

**Research**: Behavioral activation from cognitive-behavioral therapy shows that small, concrete actions help overcome avoidance and inertia.

**In Yapi**:
- Right-click a task > Helpful methods > Feeling stuck? Tiny step... (Yapi never pops this up by itself)
- Pick one step under 2 minutes; save it for later or mark it done
- Optional 1-5 mood rating before and after
- Example: "Open the doc" instead of "Write essay"
- All data saved locally, never shared

**Reference**: Martell, C. R., Dimidjian, S., & Herman-Dunn, R. (2010). *Behavioral Activation for Depression*. Guilford Press.

## 3. Time Estimation Practice (Time Blindness Support)

**Research**: Many people with ADHD experience "time blindness" - difficulty estimating how long tasks take. Practice with gentle feedback helps calibrate internal time sense.

**In Yapi**:
- Right-click a task > Helpful methods > Guess how long...
- When you tick the task done, Yapi notes the minutes since your guess
- Weekly "your guesses vs actual" insight in Patterns
- Shows whether guesses tend to be quicker, close, or longer than reality
- **No scores, no red, no judgment** - just gentle calibration
- Encouraging note: "This is practice, not a test. You're learning your own rhythm."

**Reference**: Barkley, R. A. (1997). ADHD and the Nature of Self-Control. Guilford Press.

## 4. Body Doubling

**Research**: Working alongside someone (even silently) helps many people focus. The quiet presence reduces anxiety and provides gentle accountability.

**In Yapi**:
- Enhanced focus session where the companion pet "works beside you"
- Optional start intention: "What will you work on?"
- Optional end check-in: "How did it go?"
- Calm, non-judgmental presence

**Reference**: Widely documented in ADHD communities; formal research emerging (e.g., Sibley et al., 2021 on peer accountability).

## 5. CBT Thought Check for Procrastination

**Research**: Cognitive restructuring from CBT helps identify and reframe unhelpful thoughts that drive avoidance.

**In Yapi**:
- Short prompt when you're putting something off:
  - What's the worry?
  - What's a kinder version of that thought?
  - What's the smallest step you could take?
- Right-click a task > Helpful methods > Thought check...
- Saved locally (and in backups); the smallest step becomes the task's tiny step if it has none
- Example: "It has to be perfect" → "I can try it and adjust" → "Open the doc and read one sentence"

**Reference**: Beck, J. S. (2011). *Cognitive Behavior Therapy: Basics and Beyond* (2nd ed.). Guilford Press.

## 6. Flexible Pomodoro

**Research**: Time-boxing helps focus, but rigid rules can interfere with hyperfocus. Flexibility respects neurodivergent work patterns.

**In Yapi**:
- Focus > Flexible timer..., or right-click a task > Helpful methods > Focus timer...
- Choose 10, 15, or 25 minutes
- "Keep going" adds 5 minutes; closing the sheet still records the time
- At the end: "Keep going" (hyperfocus-friendly) or "Take a break"
- No rigid rules, no shame for adjusting
- Note: "No rigid rules. If you're in flow, keep going."

**Reference**: Cirillo, F. (2006). The Pomodoro Technique. (Adaptation: flexibility for ADHD from Ramsay, J. R., 2017, *The Adult ADHD Tool Kit*.)

## 7. Habit Stacking (Tiny Habits)

**Research**: BJ Fogg's research shows that linking a new behavior to an existing anchor dramatically improves adherence.

**In Yapi**:
- Habits can have an "After I ___" field
- Example: "After I make coffee, I'll stretch for 2 minutes"
- Shown in Habits view and new-habit sheet

**Reference**: Fogg, B. J. (2019). *Tiny Habits: The Small Changes That Change Everything*. Houghton Mifflin Harcourt.

## 8. Launch at Login

**Technical feature**: macOS SMAppService integration
- Off by default
- Yapi opens quietly in the menu bar when you log in
- Main window never opens by itself

## 9. Gentle Reminders

**Research**: Action-oriented reminders are more effective than guilt-based ones. Too many reminders cause alert fatigue.

**In Yapi**:
- Off by default (Settings > Gentle reminders). It is a limit layer on top of the existing per-task "Remind me"
- Action-worded (e.g., "Time to start" not "You're late")
- Max a few per day (user configurable, default 3)
- Quiet hours (default 10 PM to 8 AM)
- Uses UserNotifications (local, no network)

**Reference**: McDaniel, M. A., & Einstein, G. O. (2007). *Prospective Memory*. Sage Publications.

## 10. Weekly Review (5 Minutes)

**Research**: Brief weekly planning reduces cognitive load. Reviewing without judgment supports goal pursuit.

**In Yapi**:
- Pick up to 3 things for the week
- Shows last week's summary with encouraging language
- **No guilt list of misses** - what didn't happen is not shown as failure
- Example summary: "You completed 8 things and kept up with 3 habits. Nice work."
- Suggestions based on what was hard (e.g., "Break down: that hard task")

**Reference**: Allen, D. (2001). *Getting Things Done*. Penguin. (Adaptation: shorter, kinder, ADHD-friendly.)

## Technical Notes

- **SwiftData schema changes**: All new fields have defaults, so existing data migrates safely via lightweight migration.
- **Backup format**: Schema version bumped to 2. Older backups (v1) import successfully; new backups include all methods data.
- **No network calls**: All features run entirely on-device.
- **Settings**: All new settings that cause notifications or login items are off by default.
- **No launchd/sudo/cron daemons**: Reminders use UserNotifications; no background services installed.
- **Pet never decays**: The companion is always calm and supportive, never judgmental.

## Privacy & Data

All methods are:
- **Local-first**: Data never leaves your Mac
- **Opt-in**: Each method can be enabled independently
- **Exportable**: Included in Yapi backups for device moves
- **Deletable**: "Delete all data" in Settings removes everything

## For Developers

Logic tests in `LogicChecks/main.swift` cover:
- Time estimation ratio calculations
- Reminder throttling logic (max per day, quiet hours)
- Weekly review date math
- Backup round-trip with all new fields

All new models:
- `PomodoroSession`
- `ThoughtCheckEntry`
- `WeeklyPlan`

TaskItem extended fields:
- `implementationIntention`
- `estimatedMinutes`, `actualMinutes`, `estimateRecordedAt`
- `tinyNextStep`, `tinyStepMoodBefore`, `tinyStepMoodAfter`, `tinyStepCompletedAt`, `stuckMarkedAt`

Habit extended field:
- `anchorBehavior`

## Academic References Summary

1. Gollwitzer, P. M. (1999). Implementation intentions. *American Psychologist*, 54(7), 493-503.
2. Martell, C. R., et al. (2010). *Behavioral Activation for Depression*. Guilford Press.
3. Barkley, R. A. (1997). *ADHD and the Nature of Self-Control*. Guilford Press.
4. Beck, J. S. (2011). *Cognitive Behavior Therapy* (2nd ed.). Guilford Press.
5. Fogg, B. J. (2019). *Tiny Habits*. Houghton Mifflin Harcourt.
6. McDaniel, M. A., & Einstein, G. O. (2007). *Prospective Memory*. Sage.
7. Allen, D. (2001). *Getting Things Done*. Penguin.

## Notes on Language

Throughout Yapi, the copy is:
- **Calm**: "Let it rest for now" not "Failed"
- **Encouraging**: "You came back to this 3 times" (progress, not shame)
- **Permission-giving**: "Missing a day changes nothing"
- **Specific**: Action-oriented, concrete steps
- **Non-clinical**: These are organizational tools, not therapy

---

*These methods are based on published research but adapted for a personal productivity context. They are not substitutes for professional mental health care. If you're struggling, please reach out to a qualified therapist or counselor.*


## Where to find each one

| Method | Where |
|---|---|
| When / I'll, tiny step, thought check, guess how long, focus timer | Right-click any task (Today, List, Upcoming) > Helpful methods |
| Body doubling | The focus timer: optional "What will you work on?", the companion "working beside you", optional "How did it go?" |
| Flexible timer | Focus > Flexible timer... |
| Habit stacking | New or edit habit sheet: "After I make coffee"; shown under the habit's schedule |
| Time estimation insight | Patterns: "Your guesses vs actual" card |
| Weekly review | Patterns > Weekly review..., menu bar More > Week, or `yapi://weekly-review`. Never opens by itself |
| Gentle reminders | Settings > Gentle reminders (off by default): daily cap and quiet hours |
| Launch at login | Settings (off by default) |

None of these use the network. Data model changes are additive (new optional
fields with defaults, three new models), so existing stores migrate in place.
Backups are schema 2; schema 1 files still import (missing fields default).
