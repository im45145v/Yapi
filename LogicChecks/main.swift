import Foundation

var failures = 0
func check(_ cond: Bool, _ msg: String) { if !cond { failures += 1; print("FAIL:", msg) } else { print("ok:", msg) } }

// TextRules
let d = TextRules.statedDuration(in: "write essay for 2 hours tomorrow")
check(d?.seconds == 7200, "duration 2h")
check(TextRules.statedDuration(in: "call mom for half an hour")?.seconds == 1800, "half an hour")
check(TextRules.statedDuration(in: "meet in 2 hours") == nil, "in 2 hours is not a duration")
check(TextRules.withBuffer(3600) == 3960, "buffer 10%")
check(TextRules.withBuffer(600) == 900, "buffer min 5m")
check(TextRules.classifyFolder("Submit BIPA assignment", folders: FolderSeed.all) == "University", "folder university")
check(TextRules.classifyFolder("call mom", folders: FolderSeed.all) == "Relationships", "folder relationships")
check(TextRules.classifyFolder("homework stuff", folders: FolderSeed.all) == nil, "no 'home' in homework")
check(TextRules.classifyFolder("prepare for PromptWars hackathon", folders: FolderSeed.all) == "Friends", "friends")
check(TextRules.classifyFolder("fix PR for engineering", folders: FolderSeed.all) == "Work", "work")
let t = "remind me to call mom tomorrow at 6pm for 20 min"
let durR = TextRules.statedDuration(in: t)!.range
let dateR = (t as NSString).range(of: "tomorrow at 6pm")
print("title:", TextRules.cleanTitle(t, removing: [durR, dateR]))
check(TextRules.cleanTitle(t, removing: [durR, dateR]) == "Call mom", "clean title")
check(TextRules.cleanTitle("submit report by", removing: []) == "Submit report", "dangling by")
check(TextRules.heuristicNames(in: "call Riya about the deck and text Arjun").contains("Riya"), "name Riya")
check(TextRules.heuristicNames(in: "meet Tomorrow").isEmpty, "not name Tomorrow")
check(TextRules.uniqueNames(["Riya","riya","Me"]) == ["Riya"], "unique names")
check(TextRules.mentionsTime("call mom tonight"), "mentions tonight")
check(!TextRules.mentionsTime("buy milk"), "no time words")
check(TextRules.hasClockTime("at 6pm"), "clock 6pm")
check(TextRules.defaultDuration(for: "call dad") == 900, "default call 15m")

// ParseMerger
let now = ISO8601DateFormatter().date(from: "2026-12-01T15:00:00Z")!
var rules = ParsedTaskData(title: "Call riya", duration: 1800, inferredFolder: nil, people: [])
let draft = ModelDraft(title: "call Riya", folderKey: "friends", people: ["Riya", "Elon"], dayOffset: 1, hour: 18, minute: 0)
let m = ParseMerger.merge(rules: rules, draft: draft, input: "remind me call riya tomorrow evening", now: now)
check(m.title == "Call Riya", "merge title")
check(m.inferredFolder == "Friends", "merge folder")
check(m.people == ["Riya"], "hallucinated person dropped: \(m.people)")
check(m.duration == 1800 && !m.durationWasStated, "model never sets a duration")
check(m.scheduledTime != nil, "model fills time when user said tomorrow evening")
check(m.source == .onDevice, "source")
let noTime = ParseMerger.merge(rules: rules, draft: draft, input: "call riya", now: now)
check(noTime.scheduledDate == nil && noTime.scheduledTime == nil, "model can't invent a time")
rules.durationWasStated = true; rules.duration = 7200
check(ParseMerger.merge(rules: rules, draft: draft, input: "x", now: now).duration == 7200, "stated duration wins")

// Ashish's runtime cases (1 Dec 2026)
let in1 = "Email Ashish Malla saying that he is a good boy"
let r1 = ParsedTaskData(title: in1, duration: 1800, inferredFolder: nil, people: TextRules.uniqueNames(["Email Ashish Malla"] + TextRules.heuristicNames(in: in1), input: in1))
check(r1.people == ["Ashish Malla"], "no verb in name, one person: \(r1.people)")
let m1 = ParseMerger.merge(rules: r1, draft: ModelDraft(title: "Respond to email", folderKey: "inbox", people: ["Email Ashish Mala", "Ashish Mala"], dayOffset: -1, hour: -1, minute: 0), input: in1, now: now)
check(m1.title == in1, "vague model title rejected: \(m1.title)")
check(m1.people == ["Ashish Malla"], "model misspelling not added, typed spelling kept: \(m1.people)")
check(!m1.durationWasStated && m1.scheduledTime == nil, "no invented duration/time")
let in1b = "Email Ashish Mala saying that he is a good boy"
check(TextRules.uniqueNames(["Email Ashish Mala", "Ashish Mala", "Ashish"], input: in1b) == ["Ashish Mala"], "heard spelling kept, not split")
let in2 = "Ask why Prem is not responding to me"
let r2 = ParsedTaskData(title: in2, duration: 1800, inferredFolder: nil, people: TextRules.uniqueNames(["Prem"], input: in2)) // NLTagger finds Prem on macOS
let m2 = ParseMerger.merge(rules: r2, draft: ModelDraft(title: "Find out why Prem is not responding", folderKey: "friends", people: ["Prem"], dayOffset: -1, hour: -1, minute: 0), input: in2, now: now)
check(m2.title == in2, "ask kept: \(m2.title)")
check(m2.people == ["Prem"], "Prem kept")
check(TextRules.acceptsModelTitle("Call Riya", rulesTitle: "Call riya", people: []), "tidy title accepted")
check(!TextRules.acceptsModelTitle("Call Riya about stuff", rulesTitle: "Call riya", people: []), "padded title rejected")
check(TextRules.cleanName("Email") == nil, "bare verb is not a name")
check(TextRules.heuristicNames(in: "Email Ashish about it") == ["Ashish"], "capital verb heuristic: \(TextRules.heuristicNames(in: "Email Ashish about it"))")
check(TextRules.spellingInInput("al", input: "alright then") == nil, "whole-word match only")

// Multi-task split (one stretch, several tasks)
let one1 = "Email Ashish Malla saying that he is a good boy"
check(TaskSplitter.split(one1) == [one1], "example 1 stays one task")
let one2 = "Ask why Prem is not responding to me"
check(TaskSplitter.split(one2) == [one2], "example 2 stays one task")
check(TaskSplitter.split("Email Ashish and tell him he is a good boy").count == 1, "plain 'and' inside one ask stays one")
let two = TaskSplitter.split("Email Ashish Malla saying he is a good boy and then ask why Prem is not responding to me")
check(two == ["Email Ashish Malla saying he is a good boy", "ask why Prem is not responding to me"], "and then -> two: \(two)")
let three = TaskSplitter.split("Call mom, also finish the SORM assignment by Friday, and text Prem I am free tomorrow")
check(three == ["Call mom", "finish the SORM assignment by Friday", "text Prem I am free tomorrow"], "three: \(three)")
if three.count == 3 {
    check(!TextRules.mentionsTime(three[0]) && TextRules.heuristicNames(in: three[0]).isEmpty, "call mom: no time, no people")
    check(TextRules.hasDayWords(three[1]) && TextRules.classifyFolder(three[1], folders: FolderSeed.all) == "University", "SORM: Friday + University")
    check(TextRules.uniqueNames(TextRules.heuristicNames(in: three[2]), input: three[2]) == ["Prem"], "text Prem: Prem only")
    check(TextRules.statedDuration(in: three.joined(separator: " ")) == nil, "no duration stated in any")
}
check(TaskSplitter.split("1. call mom\n2. buy milk\n3. text Prem").count == 3, "numbered lines")
check(TaskSplitter.split("1. call mom 2. buy milk").count == 2, "inline numbered")
check(TaskSplitter.split("meet Riya at 2. 3 pens needed").count == 1, "numbers that aren't a list")
check(TaskSplitter.split("Call mom. Buy milk on the way home.").count == 2, "two sentences, two actions")
check(TaskSplitter.split("Call mom. She wants the recipe.").count == 1, "second sentence without an action stays")
check(TaskSplitter.split("call mom also finish the essay").count == 2, "bare also between actions")
check(TaskSplitter.split("Tell Prem I also need the notes").count == 1, "also inside an ask stays")
check(TaskSplitter.split("buy milk and then").count == 1, "dangling marker is not a task")
check(TaskSplitter.split("Pick up groceries, then call dad").count == 2, ", then + verb")
check(TaskSplitter.split("Meet Riya, then the deck").count == 1, ", then without a verb stays")
// Other languages: explicit markers only, words kept as said
let hi = TaskSplitter.split("माँ को फ़ोन करना है और फिर प्रेम को मैसेज भेजना है")
check(hi == ["माँ को फ़ोन करना है", "प्रेम को मैसेज भेजना है"], "Hindi और फिर: \(hi)")
check(TaskSplitter.split("माँ को फ़ोन करना है और प्रेम से पूछना है").count == 1, "Hindi plain और stays one")
let te = TaskSplitter.split("అమ్మకు కాల్ చేయాలి ఆ తర్వాత ప్రేమ్‌కు మెసేజ్ పంపాలి")
check(te.count == 2, "Telugu ఆ తర్వాత: \(te)")

// Spelled your way
let fixes = [SpellingCorrection(heard: "Mala", written: "Malla")]
check(SpellingCorrections.apply(fixes, to: "Email Ashish Mala saying hi") == "Email Ashish Malla saying hi", "Mala -> Malla")
check(SpellingCorrections.apply([], to: "Email Ashish Mala") == "Email Ashish Mala", "no list: keep his words")
check(SpellingCorrections.apply(fixes, to: "Email Ashish Malla") == "Email Ashish Malla", "already right: untouched")
check(SpellingCorrections.apply(fixes, to: "Call Prem about Malaysia trip") == "Call Prem about Malaysia trip", "never rewrites other words")
check(SpellingCorrections.apply([SpellingCorrection(heard: "sorm", written: "SORM")], to: "finish sorm deck") == "finish SORM deck", "jargon")
check(SpellingCorrections.apply([SpellingCorrection(heard: "Ashish Mala", written: "Ashish Malla"), SpellingCorrection(heard: "Mala", written: "Mallah")], to: "Ashish  Mala and Mala") == "Ashish Malla and Mallah", "longer phrase first")
let fixedNames = TextRules.uniqueNames(TextRules.heuristicNames(in: SpellingCorrections.apply(fixes, to: "Email Ashish Mala")), input: SpellingCorrections.apply(fixes, to: "Email Ashish Mala"))
check(fixedNames == ["Ashish Malla"], "corrected name flows into people: \(fixedNames)")

// Format
check(Format.minutes(3900) == "1h 5m", "format 1h 5m")
check(Format.minutes(1800) == "30m", "format 30m")
check(Format.clock(65) == "1:05", "clock")
check(Format.spokenMinutes(720) == "12 minutes", "spoken 12 minutes")
check(Format.spokenMinutes(3900) == "1 hour 5 minutes", "spoken 1 hour 5 minutes")
check(Format.spokenMinutes(60) == "1 minute" && Format.spokenMinutes(7200) == "2 hours", "spoken singular and whole hours")
check(Format.spokenMinutes(10) == "Less than a minute" && Format.spokenMinutes(0) == "0 minutes", "spoken under a minute and zero")

// Usage engine
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
let base = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 9))!
var segs: [UsageSegment] = []
// 9:00-10:00 Xcode in 5-min slices (one stretch), 10:00-11:00 rapid switching
for i in 0..<12 { segs.append(UsageSegment(start: base.addingTimeInterval(Double(i)*300), duration: 300, appName: "Xcode", bundleID: "com.apple.dt.Xcode")) }
for i in 0..<30 { let app = i % 2 == 0 ? ("Safari","com.apple.Safari") : ("Slack","com.tinyspeck.slack"); segs.append(UsageSegment(start: base.addingTimeInterval(3600 + Double(i)*120), duration: 115, appName: app.0, bundleID: app.1)) }
// 14:00-15:00 Notes calm
for i in 0..<3 { segs.append(UsageSegment(start: base.addingTimeInterval(5*3600 + Double(i)*900), duration: 900, appName: "Notes", bundleID: "com.apple.Notes")) }
let r = UsageInsightsEngine.report(samples: segs, focus: [FocusSegment(start: base, duration: 1500)], comebackTasks: 2, days: 1, now: base.addingTimeInterval(8*3600), calendar: cal)
check(Int(r.totalTracked) == 12*300 + 30*115 + 3*900, "total tracked")
check(r.longestStretch?.appName == "Xcode" && Int(r.longestStretch!.duration) == 3600, "longest stretch merged: \(String(describing: r.longestStretch))")
check(r.hourly.count == 24, "24 buckets")
check(r.totalSwitches >= 29, "switches \(r.totalSwitches)")
check(r.topApps.first?.appName == "Xcode", "top app")
for o in r.observations { print("  obs:", o.text) }
check(r.observations.contains { $0.kind == .stretch }, "stretch observation")
check(r.observations.contains { $0.kind == .comeback }, "comeback observation")
let banned = ["lazy","wasted","failed","behind","overdue","should","streak","unproductive"]
let allText = r.observations.map(\.text).joined(separator: " ").lowercased()
check(!banned.contains { allText.contains($0) }, "no guilt words in observations")
// Capture stats (Patterns): real counts only
let cnow = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 20))!
let ev = [
    CaptureEvent(date: cnow.addingTimeInterval(-3600), spoken: true, taskCount: 3),
    CaptureEvent(date: cnow.addingTimeInterval(-7200), spoken: false, taskCount: 1),
    CaptureEvent(date: cnow.addingTimeInterval(-3 * 86400), spoken: true, taskCount: 1),
    CaptureEvent(date: cnow.addingTimeInterval(-40 * 86400), spoken: false, taskCount: 2)
]
let cs = CaptureStats.make(ev, rangeDays: 7, now: cnow, calendar: cal)
check(cs.captures == 3 && cs.tasks == 5 && cs.spoken == 2 && cs.typed == 1 && cs.daysWithCaptures == 2, "capture stats 7 days: \(cs)")
check(cs.daily.count == 84 && cs.daily.last == 2 && cs.daily.reduce(0, +) == 4, "grid has every real capture, nothing else")
check(CaptureStats.make([], rangeDays: 7, now: cnow, calendar: cal).captures == 0, "no records, no numbers")


// Habits and repeats
var hcal = Calendar(identifier: .gregorian); hcal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
let h1 = HabitParser.parse("eat almonds every morning")
check(h1?.title == "Eat almonds" && h1?.recurrence.kind == .daily && h1?.recurrence.partOfDay == "morning" && h1?.recurrence.hour == nil, "almonds every morning, no invented clock: \(String(describing: h1))")
let h2 = HabitParser.parse("eat almonds daily at 8")
check(h2?.title == "Eat almonds" && h2?.recurrence.hour == 8 && h2?.recurrence.minute == 0 && h2?.recurrence.cronExpression == "0 8 * * *", "almonds daily at 8: \(String(describing: h2))")
let h3 = HabitParser.parse("every weekday after lunch take a walk")
check(h3?.title == "Take a walk" && h3?.recurrence.weekdays == [2, 3, 4, 5, 6] && h3?.recurrence.partOfDay == "after lunch" && h3?.recurrence.hour == nil, "weekday walk: \(String(describing: h3))")
let h4 = HabitParser.parse("remind me to water the plants every Monday at 7pm")
check(h4?.title == "Water the plants" && h4?.recurrence.weekdays == [2] && h4?.recurrence.hour == 19, "plants Monday 7pm: \(String(describing: h4))")
check(h4?.recurrence.cronExpression == "0 19 * * 1", "plants as cron")
let h5 = HabitParser.parse("0 8 * * * eat almonds")
check(h5?.title == "Eat almonds" && h5?.recurrence.kind == .cron && h5?.recurrence.cron == "0 8 * * *", "cron capture: \(String(describing: h5))")
check(HabitParser.parse("every other day stretch")?.recurrence.intervalDays == 2, "every other day")
check(HabitParser.parse("call grandma every 3 days")?.recurrence.intervalDays == 3, "every 3 days")
check(HabitParser.parse("gym on mondays and thursdays at 6")?.recurrence.weekdays == [2, 5], "plural days list")
check(HabitParser.parse("gym on mondays and thursdays at 6")?.recurrence.hour == 18, "at 6 reads as evening")
// One-offs stay tasks
check(HabitParser.parse("submit the report on Monday") == nil, "on Monday is a one-off")
check(HabitParser.parse(one1) == nil && HabitParser.parse(one2) == nil, "his two sentences are not habits")
check(HabitParser.parse("Call mom tonight") == nil, "tonight is a one-off")
check(HabitParser.parse("meet at 8 for 20 min") == nil, "time alone is not a habit")
for phrase in ["eat almonds every morning", "eat almonds daily at 8", "every weekday after lunch take a walk", "remind me to water the plants every Monday at 7pm", "0 8 * * * eat almonds"] {
    check(TaskSplitter.split(phrase).count == 1, "habit phrase stays one part: \(phrase)")
}
// Habit + one-off in one stretch
let mixed = TaskSplitter.split("eat almonds every morning and then email Ashish Malla about the deck")
check(mixed.count == 2 && HabitParser.parse(mixed[0]) != nil && HabitParser.parse(mixed[1]) == nil, "habit + one-off split: \(mixed)")
check(TaskSplitter.split(one1).count == 1 && TaskSplitter.split(one2).count == 1, "his two sentences still one task each")
// Spelling still applies before habits
let spelt = SpellingCorrections.apply([SpellingCorrection(heard: "almons", written: "almonds")], to: "eat almons daily at 8")
check(HabitParser.parse(spelt)?.title == "Eat almonds", "spelling applies before habit parse")
// Occurrence math
let mon = hcal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 10))! // Monday
let tue = hcal.date(byAdding: .day, value: 1, to: mon)!
let sat = hcal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 10))!
check(h3!.recurrence.occurs(on: mon, calendar: hcal) && !h3!.recurrence.occurs(on: sat, calendar: hcal), "weekdays occur Mon not Sat")
check(h4!.recurrence.occurs(on: mon, calendar: hcal) && !h4!.recurrence.occurs(on: tue, calendar: hcal), "Mondays only")
var alt = Recurrence(); alt.intervalDays = 2; alt.anchorDay = mon
check(alt.occurs(on: mon, calendar: hcal) && !alt.occurs(on: tue, calendar: hcal) && alt.occurs(on: hcal.date(byAdding: .day, value: 2, to: mon)!, calendar: hcal), "every other day from anchor")
check(h1!.recurrence.upcoming(after: mon, count: 3, calendar: hcal).isEmpty, "no time said, no notifications")
let up = h2!.recurrence.upcoming(after: mon, count: 3, calendar: hcal)
check(up.count == 3 && hcal.component(.hour, from: up[0]) == 8 && hcal.isDate(up[0], inSameDayAs: tue), "next 8 AMs start tomorrow: \(up)")
check(h1!.recurrence.placementHour == 9 && h3!.recurrence.placementHour == 14, "placement from part of day")
// Cron
let cr = CronSchedule("*/15 9-17 * * 1-5")
check(cr != nil && cr!.minutes == [0, 15, 30, 45] && cr!.hours.count == 9 && cr!.weekdays == [2, 3, 4, 5, 6], "cron fields")
check(CronSchedule("0 8 * * 7")?.weekdays == [1] && CronSchedule("0 8 * * sun")?.weekdays == [1], "cron Sunday as 7 and sun")
check(CronSchedule("61 8 * * *") == nil && CronSchedule("0 8 * *") == nil && CronSchedule("eat almonds now please ok") == nil, "bad cron rejected")
let nx = CronSchedule("30 7 * * 1")!.next(after: tue, calendar: hcal)!
check(hcal.component(.weekday, from: nx) == 2 && hcal.component(.hour, from: nx) == 7 && hcal.component(.minute, from: nx) == 30, "cron next Monday 7:30")
check(CronSchedule("0 9 1,15 * 1")!.occurs(onDay: mon, calendar: hcal), "cron dom OR dow")
check(CronSchedule("0 8 * * *")!.describe(calendar: hcal).hasPrefix("Every day"), "cron in words: \(CronSchedule("0 8 * * *")!.describe(calendar: hcal))")
check(!h3!.recurrence.describe(calendar: hcal).contains("\u{2014}"), "no em dash in words")
print("  words:", h1!.recurrence.describe(calendar: hcal), "|", h2!.recurrence.describe(calendar: hcal), "|", h3!.recurrence.describe(calendar: hcal), "|", h4!.recurrence.describe(calendar: hcal))

// Easy to leave: parked draft
let dd = UserDefaults(suiteName: "yapi-logic-\(UUID().uuidString)")!
let t0 = Date(timeIntervalSince1970: 1_800_000_000)
CaptureDraft.park("  call the bank about  ", defaults: dd, now: t0)
check(CaptureDraft.recent(defaults: dd, now: t0.addingTimeInterval(60)) == "call the bank about", "draft comes back soon after")
check(CaptureDraft.recent(defaults: dd, now: t0.addingTimeInterval(16 * 60)) == nil, "draft forgotten after 15 min")
check(CaptureDraft.recent(defaults: dd, now: t0.addingTimeInterval(60)) == nil, "stale draft cleared for good")
CaptureDraft.park("   ", defaults: dd, now: t0)
check(CaptureDraft.recent(defaults: dd, now: t0) == nil, "empty text never parked")

// Commands about existing items
check(CaptureCommand.parse("I finished the Maggi") == .complete(query: "Maggi"), "finished the Maggi: \(String(describing: CaptureCommand.parse("I finished the Maggi")))")
check(CaptureCommand.parse("done with the essay") == .complete(query: "essay"), "done with")
check(CaptureCommand.parse("mark call mom as done") == .complete(query: "call mom"), "mark as done")
check(CaptureCommand.parse("the SORM assignment is done") == .complete(query: "SORM assignment"), "X is done")
if case .move(let q, let t)? = CaptureCommand.parse("move the SORM assignment to tomorrow") {
    check(q == "SORM assignment" && t.day == .tomorrow && t.hour == nil, "move SORM to tomorrow")
} else { check(false, "move SORM to tomorrow parsed") }
if case .move(let q, let t)? = CaptureCommand.parse("push call mom to friday at 5pm") {
    check(q == "call mom" && t.day == .weekday(6) && t.hour == 17, "push to friday 5pm")
} else { check(false, "push to friday parsed") }
if case .move(_, let t)? = CaptureCommand.parse("postpone gym tonight") { check(t.day == .evening, "postpone tonight") } else { check(false, "postpone tonight parsed") }
check(CaptureCommand.parse("skip almonds today") == .skipToday(query: "almonds"), "skip almonds today")
check(CaptureCommand.parse("no almonds today") == .skipToday(query: "almonds"), "no X today")
check(CaptureCommand.parse("no sugar after 8") == nil, "no X without today is not a skip")
// Not commands: normal captures stay captures
for phrase in ["call mom", "finish the essay by 5", "eat almonds every morning", "move out boxes", "Email Ashish Malla saying that he is a good boy", "Ask why Prem is not responding to me", "email the move to tomorrow team"] {
    check(CaptureCommand.parse(phrase) == nil, "not a command: \(phrase)")
}
// Matching
let ida = UUID(), idb = UUID(), idc = UUID()
let cands = [ItemMatcher.Candidate(id: ida, title: "Cook Maggi"), ItemMatcher.Candidate(id: idb, title: "Submit SORM assignment"), ItemMatcher.Candidate(id: idc, title: "Eat almonds")]
check(ItemMatcher.best("Maggi", in: cands) == ida, "match Maggi")
check(ItemMatcher.best("SORM assignment", in: cands) == idb, "match SORM")
check(ItemMatcher.best("almonds", in: cands) == idc, "match almonds (plural)")
check(ItemMatcher.best("essay", in: cands) == nil, "no match, nothing changed")
check(ItemMatcher.best("assignment for physics", in: cands) == nil, "weak match refused")
// Move targets
var mcal = Calendar(identifier: .gregorian); mcal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
let tue10 = mcal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 10))! // Tuesday
let had = mcal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 16, minute: 30))!
let mv1 = MoveTarget(day: .tomorrow).resolve(now: tue10, currentTime: had, calendar: mcal)
check(mcal.component(.day, from: mv1.day) == 2 && mv1.time.map { mcal.component(.hour, from: $0) } == 16, "tomorrow keeps 4:30")
let mv2 = MoveTarget(day: .tomorrow).resolve(now: tue10, currentTime: nil, calendar: mcal)
check(mv2.time == nil, "untimed stays untimed")
let mv3 = MoveTarget(day: .nextWeek).resolve(now: tue10, currentTime: nil, calendar: mcal)
check(mcal.component(.weekday, from: mv3.day) == 2 && mcal.component(.day, from: mv3.day) == 7, "next week is Monday 7th")
let mv4 = MoveTarget(day: .weekday(3)).resolve(now: tue10, currentTime: nil, calendar: mcal)
check(mcal.component(.day, from: mv4.day) == 8, "Tuesday means next Tuesday")
let mv5 = MoveTarget(day: .evening).resolve(now: tue10, currentTime: nil, calendar: mcal)
check(mv5.time.map { mcal.component(.hour, from: $0) } == 18, "tonight 6 PM")
// Commands still split from tasks in one stretch
let cmix = TaskSplitter.split("I finished the Maggi and then call mom at 6")
check(cmix.count == 2 && CaptureCommand.parse(cmix[0]) != nil && CaptureCommand.parse(cmix[1]) == nil, "command + task split: \(cmix)")

// MARK: Calendar helper (EventProposalParser)
let ecal = Calendar.current
let enow = Date()
let etomorrow = ecal.date(byAdding: .day, value: 1, to: ecal.startOfDay(for: enow))!
check(EventProposalParser.explicitIntent("add to calendar: meeting with Prem tomorrow 4pm for 30 min") == "meeting with Prem tomorrow 4pm for 30 min", "intent: add to calendar prefix")
check(EventProposalParser.explicitIntent("Add dentist friday 10am to my Google Calendar") == "dentist friday 10am", "intent: trailing to my google calendar")
check(EventProposalParser.explicitIntent("calendar: standup 9:30am") == "standup 9:30am", "intent: calendar colon")
check(EventProposalParser.explicitIntent("schedule call with Riya tomorrow 5pm") == "call with Riya tomorrow 5pm", "intent: schedule")
check(EventProposalParser.explicitIntent("call mom at 6") == nil, "no intent: plain task")
check(EventProposalParser.explicitIntent("buy a calendar for my desk") == nil, "no intent: calendar as a thing")
check(EventProposalParser.explicitIntent("add to calendar") == nil, "no intent: nothing after the words")
// Date words come from NSDataDetector, which exists only on Apple platforms.
// On Linux these are skipped; the macOS CI job runs them.
#if canImport(Darwin)
if let e1 = EventProposalParser.parse("meeting with Prem tomorrow 4pm for 30 min", now: enow) {
    check(e1.title == "Meeting with Prem", "event title: \(e1.title)")
    check(ecal.isDate(e1.start, inSameDayAs: etomorrow), "event day tomorrow")
    check(ecal.component(.hour, from: e1.start) == 16 && ecal.component(.minute, from: e1.start) == 0, "event 4 PM")
    check(e1.durationMinutes == 30 && e1.durationWasStated && e1.timeWasStated, "event 30 min stated")
} else { check(false, "event parse 1") }
if let e2 = EventProposalParser.parse("dentist tomorrow 10am to 11:30am", now: enow) {
    check(e2.title == "Dentist", "range title: \(e2.title)")
    check(ecal.component(.hour, from: e2.start) == 10 && e2.durationMinutes == 90, "range 10 to 11:30 is 90 min (\(e2.durationMinutes))")
    check(ecal.isDate(e2.start, inSameDayAs: etomorrow), "range keeps tomorrow")
} else { check(false, "event parse 2") }
if let e3 = EventProposalParser.parse("review tomorrow 4-5:30pm", now: enow) {
    check(ecal.component(.hour, from: e3.start) == 16 && e3.durationMinutes == 90, "4-5:30pm (\(ecal.component(.hour, from: e3.start)), \(e3.durationMinutes))")
} else { check(false, "event parse 3") }
if let e4 = EventProposalParser.parse("team sync tomorrow", now: enow) {
    check(!e4.timeWasStated && !e4.durationWasStated, "no time, no length: both guessed")
    check(ecal.component(.hour, from: e4.start) == 9 && e4.durationMinutes == 30, "guess 9 AM, 30 min")
    check(e4.title == "Team sync", "title team sync: \(e4.title)")
} else { check(false, "event parse 4") }
if let e5 = EventProposalParser.parse("call with Riya tomorrow 6pm for 1 hour", now: enow) {
    check(e5.durationMinutes == 60 && ecal.component(.hour, from: e5.start) == 18, "1 hour at 6 PM")
    check(e5.title == "Call with Riya", "title keeps person, no invented people: \(e5.title)")
} else { check(false, "event parse 5") }
#else
print("skip: event date parsing needs NSDataDetector (Apple only)")
#endif
check(EventProposalParser.looksLikeEvent("meeting with Prem tomorrow 4pm"), "looks like event")
check(!EventProposalParser.looksLikeEvent("buy milk at 5pm"), "task is not an event")
check(!EventProposalParser.looksLikeEvent("meeting notes"), "no time, no offer")
check(EventProposalParser.split(minutes: 90) == (1, 30) && EventProposalParser.split(minutes: 30) == (0, 30), "hours and minutes split")
let ist = TimeZone(identifier: "Asia/Kolkata")!
let fixed = ISO8601DateFormatter().date(from: "2026-12-04T10:30:00Z")!
check(EventProposalParser.naiveISO(fixed, timeZone: ist) == "2026-12-04T16:00:00", "naive ISO in IST")
check(EventProposalParser.rfc3339(fixed, timeZone: ist) == "2026-12-04T16:00:00+05:30", "RFC3339 with offset: \(EventProposalParser.rfc3339(fixed, timeZone: ist))")

// MARK: Backup round trip (YapiBackup)
var bk = YapiBackup()
bk.appVersion = "2.0"
bk.exportedAt = ISO8601DateFormatter().date(from: "2026-12-03T07:00:00Z")!
let pid = UUID(), tid = UUID(), hid = UUID(), jid = UUID()
bk.folders = [.init(id: UUID(), name: "Work", colorHex: "#5B7FA6", iconName: "briefcase", keywords: ["pr"], sortOrder: 1)]
bk.people = [.init(id: pid, name: "Prem", extractedFrom: "find out why Prem", firstMentioned: bk.exportedAt)]
bk.tasks = [.init(id: tid, title: "Find out why Prem is not responding", notes: "", rawInput: "find out why Prem", createdAt: bk.exportedAt,
                  scheduledDate: nil, scheduledTime: nil, duration: 1800, durationWasStated: false, completed: false, remindMe: false,
                  completedAt: nil, markedAsHard: false, returnCount: 0, inferredFolder: nil, parsedBy: "rules", userEditedFields: false,
                  lastTouchedAt: bk.exportedAt, isResting: false, peopleIDs: [pid])]
bk.habits = [.init(id: hid, title: "Eat almonds", rawInput: "every morning eat almonds", createdAt: bk.exportedAt, recurrenceJSON: "{\"kind\":\"daily\"}",
                   cron: "", folderName: nil, remindersOn: false, isPaused: false, doneDays: ["2026-12-01", "2026-12-02"], skippedDays: [])]
bk.journal = [.init(id: jid, timestamp: bk.exportedAt, text: "felt calm", audioFileName: nil, duration: 0, transcribedOnDevice: true)]
bk.settings = YapiBackup.exportableSettings(from: [
    "yapi.parser.onDeviceEnabled": NSNumber(value: true),
    "yapi.speech.language": "en-IN",
    "yapi.capture.count": NSNumber(value: 3),
    "yapi.composio.enabled": NSNumber(value: true),
    "yapi.composio.connectedAccountId": "ca_123",
    "yapi.backup.folderBookmark": "bookmark",
    "yapi.someApiKey": "sk-should-not-leak",
    "AppleLanguages": ["en"]
])
check(bk.settings["yapi.parser.onDeviceEnabled"] == .bool(true), "bool setting kept as bool")
check(bk.settings["yapi.capture.count"] == .int(3), "int setting kept as int")
check(bk.settings["yapi.speech.language"] == .string("en-IN"), "string setting kept")
check(bk.settings.count == 3, "only plain yapi.* non-secret settings (\(bk.settings.keys.sorted()))")
if let data = try? bk.encoded(), let json = String(data: data, encoding: .utf8) {
    check(!json.lowercased().contains("composio") && !json.contains("sk-should-not-leak") && !json.contains("bookmark"), "no secrets or per-Mac links in the file")
    check(json.contains("\"schemaVersion\" : 2"), "schemaVersion written")
    let back = try? YapiBackup.decode(data)
    check(back == bk, "backup round trip is identical")
    check(back?.counts == YapiBackup.Counts(tasks: 1, habits: 1, checkIns: 2, journal: 1, folders: 1, people: 1, focus: 0, captures: 0, settings: 3), "counts")
    let newer = json.replacingOccurrences(of: "\"schemaVersion\" : 2", with: "\"schemaVersion\" : 99")
    do { _ = try YapiBackup.decode(Data(newer.utf8)); check(false, "newer version rejected") }
    catch { check((error as? YapiBackup.ReadError) == .newerVersion(99), "newer version rejected") }
    let notOurs = json.replacingOccurrences(of: "\"app\" : \"Yapi\"", with: "\"app\" : \"Other\"")
    do { _ = try YapiBackup.decode(Data(notOurs.utf8)); check(false, "foreign file rejected") }
    catch { check((error as? YapiBackup.ReadError) == .notAYapiBackup, "foreign file rejected") }
} else { check(false, "backup encodes") }
let plan = bk.mergePlan(existingTaskIDs: [tid], existingHabitIDs: [], existingJournalIDs: [], existingFolderNames: ["work"])
check(plan == YapiBackup.MergePlan(newTasks: 0, newHabits: 1, newJournal: 1, newFolders: 0, skipped: 1), "merge dedupes by id")
check(YapiBackup.mergedDays(["2026-12-02", "2026-12-01"], ["2026-12-02", "2026-12-03"]) == ["2026-12-01", "2026-12-02", "2026-12-03"], "check-ins union")
check(YapiBackup.fileName(for: bk.exportedAt) == "Yapi-Backup-2026-12-03.yapibackup", "file name")

// MARK: Evidence-informed methods (MethodsLogic)
// Time estimation
let est1 = MethodsLogic.EstimateRecord(estimated: 30, actual: 45, date: Date())
check(abs(est1.ratio - 1.5) < 0.01, "estimation ratio 45/30 = 1.5")
let est2 = MethodsLogic.EstimateRecord(estimated: 60, actual: 50, date: Date())
check(abs(est2.ratio - 0.83) < 0.02, "estimation ratio 50/60 about 0.83")
let insight = MethodsLogic.estimateInsight(from: [est1, est2])
check(insight != nil && insight!.totalEstimates == 2, "insight from 2 estimates")
check(insight!.ratioText == "about what you guess", "ratio text: \(insight!.ratioText)")
check(MethodsLogic.estimateInsight(from: [est1, est2])?.encouragement == insight?.encouragement, "encouragement is stable")
check(MethodsLogic.estimateInsight(from: []) == nil, "no insight from empty")
let guessAt = hcal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 10))!
check(MethodsLogic.actualMinutes(from: guessAt, to: guessAt.addingTimeInterval(42 * 60)) == 42, "actual minutes since guess")
check(MethodsLogic.actualMinutes(from: guessAt, to: guessAt.addingTimeInterval(5)) == 1, "at least 1 minute")

// Reminder limits (quiet hours and a daily cap)
let limits = MethodsLogic.ReminderLimits(maxPerDay: 3, quietStartHour: 22, quietEndHour: 8)
let morning = hcal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 9))!
let night = hcal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 23))!
check(limits.allows(at: morning, alreadyThatDay: 0, calendar: hcal), "can remind in the morning")
check(!limits.allows(at: night, alreadyThatDay: 0, calendar: hcal), "quiet at 11 PM")
check(limits.isQuiet(hour: 23) && limits.isQuiet(hour: 7) && !limits.isQuiet(hour: 12), "quiet hours wrap midnight")
check(!limits.allows(at: morning, alreadyThatDay: 3, calendar: hcal), "daily cap")
let siesta = MethodsLogic.ReminderLimits(maxPerDay: 3, quietStartHour: 13, quietEndHour: 15)
check(siesta.isQuiet(hour: 14) && !siesta.isQuiet(hour: 15) && !siesta.isQuiet(hour: 9), "daytime quiet hours")
check(!MethodsLogic.ReminderLimits(maxPerDay: 3, quietStartHour: 8, quietEndHour: 8).isQuiet(hour: 8), "same start and end means no quiet hours")

// Week starts on Monday
let weekStart = MethodsLogic.weekStart(for: cnow, calendar: hcal)
check(hcal.component(.weekday, from: weekStart) == 2, "week starts on Monday: \(weekStart)")
let sunday = hcal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 20))!
check(hcal.isDate(MethodsLogic.weekStart(for: sunday, calendar: hcal), inSameDayAs: hcal.date(from: DateComponents(year: 2026, month: 11, day: 30))!), "Sunday belongs to the week that began Monday")

// When / I'll
let whenText = MethodsLogic.intentionText(when: "I sit down after lunch", then: "open the doc")
check(whenText == "When I sit down after lunch, I'll open the doc", "intention text: \(whenText)")
let parts = MethodsLogic.intentionParts(whenText)
check(parts.cue == "I sit down after lunch" && parts.action == "open the doc", "intention parts: \(parts)")
check(MethodsLogic.intentionText(when: "", then: "") == "", "empty intention")
check(!whenText.contains("\u{2014}"), "no em dash in intention")

// Habit anchor line
check(MethodsLogic.scheduleLine(schedule: "Every morning", anchor: "After I make coffee") == "Every morning, after I make coffee", "anchor with After")
check(MethodsLogic.scheduleLine(schedule: "Every morning", anchor: "I brush my teeth") == "Every morning, after I brush my teeth", "anchor without After")
check(MethodsLogic.scheduleLine(schedule: "Every day", anchor: "  ") == "Every day", "no anchor")

// MARK: Learning real durations (DurationLearning)
var durCal = Calendar(identifier: .gregorian)
durCal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
let durMonday = durCal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 10, minute: 0))!
let durWednesday = durCal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 10, minute: 0))!
check(durCal.component(.weekday, from: durMonday) == 2, "2026-11-30 is a Monday")
check(DurationLearning.actualMinutes(guessedAt: durMonday, completedAt: durWednesday, focusSeconds: 22 * 60, calendar: durCal) == 22,
      "22 focus minutes beat a 3-day wall clock")
check(DurationLearning.actualMinutes(guessedAt: durMonday, completedAt: durWednesday, focusSeconds: 0, calendar: durCal) == nil,
      "Monday guess finished Wednesday with no focus gives nil")
check(DurationLearning.actualMinutes(guessedAt: durMonday, completedAt: durMonday.addingTimeInterval(40 * 60), focusSeconds: 0, calendar: durCal) == 40,
      "same-day 40 minutes with no focus uses the wall clock")
let durLate = durCal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 23, minute: 30))!
check(DurationLearning.actualMinutes(guessedAt: durLate, completedAt: durLate.addingTimeInterval(60 * 60), focusSeconds: 0, calendar: durCal) == nil,
      "an hour across midnight is not the same day")
check(DurationLearning.actualMinutes(guessedAt: durMonday, completedAt: durMonday.addingTimeInterval(5 * 3600), focusSeconds: 0, calendar: durCal) == nil,
      "over 4 hours on one day gives nil")
check(DurationLearning.actualMinutes(guessedAt: nil, completedAt: durMonday, focusSeconds: 0, calendar: durCal) == nil,
      "no guess and no focus gives nil")
let durSpans = [
    DurationLearning.FocusSpan(start: durMonday.addingTimeInterval(-7200), end: durMonday.addingTimeInterval(-6000), seconds: 1200),
    DurationLearning.FocusSpan(start: durMonday.addingTimeInterval(3600), end: durMonday.addingTimeInterval(4800), seconds: 1200),
    DurationLearning.FocusSpan(start: durMonday.addingTimeInterval(7200), end: nil, seconds: 0)
]
check(DurationLearning.focusSeconds(durSpans, since: durMonday, now: durMonday.addingTimeInterval(7800)) == 1800,
      "focus since the guess: 20 min done plus 10 min running")
check(DurationLearning.focusSeconds(durSpans, since: nil, now: durMonday.addingTimeInterval(7 * 86400)) == 2400,
      "a session left running for days is not counted")
let durMedian = DurationLearning.medianRatio([1.0, 1.1, 10])
check(durMedian != nil && abs(durMedian! - 1.1) < 0.0001, "median of ratios [1.0, 1.1, 10] is 1.1")
check(DurationLearning.medianRatio([]) == nil, "no ratios, no median")
let durOutlier = MethodsLogic.estimateInsight(from: [
    MethodsLogic.EstimateRecord(estimated: 30, actual: 30, date: durMonday),
    MethodsLogic.EstimateRecord(estimated: 30, actual: 33, date: durMonday),
    MethodsLogic.EstimateRecord(estimated: 30, actual: 2880, date: durMonday),
    MethodsLogic.EstimateRecord(estimated: 30, actual: 0, date: durMonday)
])
check(durOutlier?.ratioText == Copy.estimateRatioAbout && durOutlier?.totalEstimates == 3,
      "one outlier does not flip the insight, and a missing actual is ignored")
let durKey = DurationLearning.kindKey(title: "Call mom about Sunday", folder: "Relationships")
check(durKey == "call|relationships", "kind key: \(durKey ?? "nil")")
check(DurationLearning.kindKey(title: "I'll need to call dad", folder: "Relationships") == durKey, "filler words skipped")
check(DurationLearning.kindKey(title: "\u{092E}\u{093E}\u{0901} \u{0915}\u{094B} \u{092B}\u{093C}\u{094B}\u{0928}", folder: nil) == nil, "non-Latin title gives nil")
check(DurationLearning.kindKey(title: "Write intro", folder: nil) == "write|", "no folder")
let durHistory = [20, 23, 30].map { DurationLearning.Sample(key: "write|work", minutes: $0) }
check(DurationLearning.suggestedMinutes(key: "write|work", history: Array(durHistory.prefix(2))) == nil, "two samples give no suggestion")
check(DurationLearning.suggestedMinutes(key: "write|work", history: durHistory) == 25, "samples [20, 23, 30] suggest 25")
check(DurationLearning.suggestedMinutes(key: "call|work", history: durHistory) == nil, "other kinds don't count")
check(DurationLearning.suggestedMinutes(key: "write|work", history: [400, 500, 600].map { DurationLearning.Sample(key: "write|work", minutes: $0) }) == 180,
      "suggestion kept to 180")
check(DurationLearning.suggestedMinutes(key: "write|work", history: [1, 2, 2].map { DurationLearning.Sample(key: "write|work", minutes: $0) }) == 5,
      "suggestion at least 5")

// Schema 1 backups still import (no methods fields at all)
let v1JSON = """
{"schemaVersion":1,"app":"Yapi","appVersion":"1.0","exportedAt":"2026-12-01T05:00:00Z",
 "folders":[],"people":[],"journal":[],"focusSessions":[],"captures":[],"settings":{},
 "tasks":[{"id":"\(tid.uuidString)","title":"Cook Maggi","notes":"","rawInput":"cook maggi","createdAt":"2026-12-01T05:00:00Z",
   "duration":1800,"durationWasStated":false,"completed":false,"remindMe":false,"markedAsHard":false,"returnCount":0,
   "parsedBy":"rules","userEditedFields":false,"lastTouchedAt":"2026-12-01T05:00:00Z","isResting":false,"peopleIDs":[]}],
 "habits":[{"id":"\(hid.uuidString)","title":"Eat almonds","rawInput":"every morning eat almonds","createdAt":"2026-12-01T05:00:00Z",
   "recurrenceJSON":"{}","cron":"","remindersOn":false,"isPaused":false,"doneDays":["2026-12-01"],"skippedDays":[]}]}
"""
do {
    let old = try YapiBackup.decode(Data(v1JSON.utf8))
    check(old.schemaVersion == 1 && old.tasks.count == 1 && old.habits.count == 1, "schema 1 file reads")
    check(old.tasks[0].implementationIntention == "" && old.tasks[0].estimatedMinutes == 0, "schema 1 task gets method defaults")
    check(old.habits[0].anchorBehavior == "" && old.pomodoroSessions.isEmpty && old.weeklyPlans.isEmpty, "schema 1 habit and lists default")
} catch {
    check(false, "schema 1 file reads: \(error)")
}

// Backup round-trip with new fields
struct Minimal {
    let taskWithMethods: YapiBackup.TaskDTO
    let habitWithAnchor: YapiBackup.HabitDTO
    let pomodoro: YapiBackup.PomodoroDTO
    let thoughtCheck: YapiBackup.ThoughtCheckDTO
    let weeklyPlan: YapiBackup.WeeklyPlanDTO
}
let testNow = Date()
let minimal = Minimal(
    taskWithMethods: YapiBackup.TaskDTO(
        id: UUID(), title: "Test", notes: "", rawInput: "test", createdAt: testNow,
        scheduledDate: nil, scheduledTime: nil, duration: 1800, durationWasStated: false,
        completed: false, remindMe: false, completedAt: nil, markedAsHard: false, returnCount: 0,
        inferredFolder: nil, parsedBy: "rules", userEditedFields: false, lastTouchedAt: testNow,
        isResting: false, peopleIDs: [], implementationIntention: "When I open laptop", estimatedMinutes: 25,
        actualMinutes: 30, estimateRecordedAt: testNow, tinyNextStep: "Open the doc",
        tinyStepMoodBefore: 2, tinyStepMoodAfter: 4, tinyStepCompletedAt: testNow, stuckMarkedAt: testNow
    ),
    habitWithAnchor: YapiBackup.HabitDTO(
        id: UUID(), title: "Stretch", rawInput: "stretch after coffee", createdAt: testNow,
        recurrenceJSON: "{\"kind\":\"daily\"}", cron: "", folderName: nil, remindersOn: false,
        isPaused: false, doneDays: [], skippedDays: [], anchorBehavior: "After I make coffee"
    ),
    pomodoro: YapiBackup.PomodoroDTO(
        id: UUID(), startedAt: testNow, endedAt: testNow.addingTimeInterval(900), plannedDuration: 900,
        actualDuration: 900, keptGoing: true, completedFullDuration: true, taskTitle: "Test",
        intention: "Write the intro", checkIn: "Got the first part done"
    ),
    thoughtCheck: YapiBackup.ThoughtCheckDTO(
        id: UUID(), createdAt: testNow, aboutWhat: "Essay", worry: "Won't be perfect",
        kinderThought: "Can revise", smallestStep: "Open doc"
    ),
    weeklyPlan: YapiBackup.WeeklyPlanDTO(
        id: UUID(), weekStartDate: weekStart, createdAt: testNow,
        intentions: ["Finish essay", "Call mom", "Exercise 3x"], lastWeekReflection: "Good week"
    )
)
var backup = YapiBackup()
backup.schemaVersion = 2
backup.tasks = [minimal.taskWithMethods]
backup.habits = [minimal.habitWithAnchor]
backup.pomodoroSessions = [minimal.pomodoro]
backup.thoughtChecks = [minimal.thoughtCheck]
backup.weeklyPlans = [minimal.weeklyPlan]
let encoded = try! backup.encoded()
let decoded = try! YapiBackup.decode(encoded)
check(decoded.schemaVersion == 2, "schema version 2")
check(decoded.tasks.first?.implementationIntention == "When I open laptop", "implementation intention survives")
check(decoded.tasks.first?.estimatedMinutes == 25 && decoded.tasks.first?.actualMinutes == 30, "estimates survive")
check(decoded.tasks.first?.tinyNextStep == "Open the doc", "tiny step survives")
check(decoded.habits.first?.anchorBehavior == "After I make coffee", "anchor survives")
check(decoded.pomodoroSessions.first?.plannedDuration == 900, "pomodoro survives")
check(decoded.pomodoroSessions.first?.intention == "Write the intro" && decoded.pomodoroSessions.first?.checkIn == "Got the first part done", "body doubling notes survive")
check(decoded.thoughtChecks.first?.worry == "Won't be perfect", "thought check survives")
check(decoded.weeklyPlans.first?.intentions.count == 3, "weekly plan survives: \(decoded.weeklyPlans.first?.intentions ?? [])")
check(decoded.counts.pomodoros == 1 && decoded.counts.thoughtChecks == 1 && decoded.counts.weeklyPlans == 1, "counts right")

// Calendar events on the week and month views
var cevCal = Calendar(identifier: .gregorian)
cevCal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
let cevDay = cevCal.date(from: DateComponents(year: 2026, month: 12, day: 14))!
let cevNext = cevCal.date(byAdding: .day, value: 1, to: cevDay)!
let cevLateStart = cevCal.date(bySettingHour: 23, minute: 0, second: 0, of: cevDay)!
let cevLateEnd = cevCal.date(byAdding: .hour, value: 2, to: cevLateStart)!
check(CalendarEventLayout.touches(start: cevLateStart, end: cevLateEnd, day: cevDay, calendar: cevCal), "late event touches its day")
check(CalendarEventLayout.touches(start: cevLateStart, end: cevLateEnd, day: cevNext, calendar: cevCal), "late event touches the next day")
let cevFirst = CalendarEventLayout.clamp(start: cevLateStart, end: cevLateEnd, to: cevDay, calendar: cevCal)
check(cevFirst?.start == cevLateStart && cevFirst?.end == cevNext, "first part ends at midnight")
let cevSecond = CalendarEventLayout.clamp(start: cevLateStart, end: cevLateEnd, to: cevNext, calendar: cevCal)
check(cevSecond?.start == cevNext && cevSecond?.end == cevLateEnd, "second part starts at midnight")
check(!CalendarEventLayout.touches(start: cevDay, end: cevNext, day: cevNext, calendar: cevCal), "ends at midnight: not the next day")
let cevNoon = cevCal.date(bySettingHour: 12, minute: 0, second: 0, of: cevDay)!
check(CalendarEventLayout.touches(start: cevNoon, end: cevNoon, day: cevDay, calendar: cevCal), "zero-length event still shows")
check(CalendarEventLayout.clamp(start: cevNoon, end: cevNoon, to: cevNext, calendar: cevCal) == nil, "zero-length event only on its day")
check(CalendarEventLayout.days(for: cevLateStart, end: cevLateEnd, among: [cevDay, cevNext, cevCal.date(byAdding: .day, value: 2, to: cevDay)!], calendar: cevCal) == [cevDay, cevNext], "days an event touches")
check(CalendarEventLayout.dedupeKey(title: "Standup  with Prem", start: cevNoon, isAllDay: false) == CalendarEventLayout.dedupeKey(title: "standup with prem", start: cevNoon.addingTimeInterval(20), isAllDay: false), "same meeting, same key")
check(CalendarEventLayout.deduped(["a", "b", "a", "c"], key: { $0 }) == ["a", "b", "c"], "deduped keeps first")
check(CalendarEventLayout.ordered((true, cevNoon, "b"), (false, cevDay, "a")), "all-day first")
check(CalendarEventLayout.ordered((false, cevDay, "z"), (false, cevNoon, "a")), "then by start")

// Folders: his own folders, renames, removal, the catalog and the merge
FolderCatalog.reset()
check(FolderSeed.named("work")?.modelKey == "work", "catalog starts with defaults")
check(FolderCatalog.name(forModelKey: "friends") == "Friends", "model key to default name")
check(!FolderCatalog.isOwnFolder("Work") && !FolderCatalog.isOwnFolder(nil), "defaults are not own folders")

check(FolderRules.problem(with: "  ", existing: []) == .empty, "empty name")
check(FolderRules.problem(with: "inbox", existing: []) == .inbox, "Inbox is reserved")
check(FolderRules.problem(with: "work", existing: ["Work"]) == .taken("Work"), "name taken, any case")
check(FolderRules.problem(with: "work", existing: ["Friends"], renaming: "Work") == nil, "case-only rename allowed")
check(FolderRules.problem(with: String(repeating: "a", count: 25), existing: []) == .tooLong, "name too long")
check(FolderRules.problem(with: "  Side   projects ", existing: ["Work"]) == nil, "fine name")
check(FolderRules.cleanName("  Side   projects ") == "Side projects", "name spaces tidied")
check(FolderRules.canAdd(count: 11) && !FolderRules.canAdd(count: 12), "folder limit")
check(!FolderNameProblem.taken("Work").message.isEmpty, "problem has words")

check(FolderRules.parseKeywords("Gym, run ,yoga\nrun;; case  study") == ["gym", "run", "yoga", "case study"], "keywords parsed: \(FolderRules.parseKeywords("Gym, run ,yoga\nrun;; case  study"))")
check(FolderRules.keywordsText(["gym", "run"]) == "gym, run", "keywords text")
check(FolderRules.nextSortOrder(existing: FolderSeed.all) == 4, "new folder after the defaults, before Inbox")

let moveUp = FolderRules.reordered(FolderSeed.all, moving: "Work", by: -1)
check(moveUp == ["Work": 0, "University": 1], "move Work up: \(moveUp)")
check(FolderRules.reordered(FolderSeed.all, moving: "University", by: -1).isEmpty, "first can't move up")
check(FolderRules.reordered(FolderSeed.all, moving: "Relationships", by: 1).isEmpty, "Inbox stays last")
check(FolderRules.reordered(FolderSeed.all, moving: "Inbox", by: -1).isEmpty, "Inbox never moves")

check(FolderRules.reassigned("work", from: "Work", to: "Job") == "Job", "rename follows, any case")
check(FolderRules.reassigned("Friends", from: "Work", to: "Job") == "Friends", "other folders untouched")
check(FolderRules.reassigned("Work", from: "Work", to: nil) == nil, "removed folder goes to Inbox")
check(FolderRules.reassigned(nil, from: "Work", to: "Job") == nil, "Inbox stays Inbox")

let shared = FolderRules.sharedWords(["interview", "gym"], others: FolderSeed.all)
check(shared.count == 1 && shared[0].folder == "Work" && shared[0].word == "interview", "shared words found")

let gym = FolderSeed(name: "Gym", colorHex: "#6FC2C4", iconName: "dumbbell.fill", keywords: ["gym", "run", "yoga"], sortOrder: 4)
check(FolderRules.preview("go for a run tomorrow", draft: gym, replacing: nil, catalog: FolderSeed.all) == "Gym", "preview new folder")
check(FolderRules.preview("buy milk", draft: gym, replacing: nil, catalog: FolderSeed.all) == "Inbox", "preview unsure is Inbox")
let unnamed = FolderSeed(name: "", colorHex: "#6FC2C4", iconName: "dumbbell.fill", keywords: ["gym"], sortOrder: 4)
check(FolderRules.preview("gym at 7", draft: unnamed, replacing: nil, catalog: FolderSeed.all) == Copy.folderThisOne, "unnamed folder previews as this folder")
let workLess = FolderSeed(name: "Work", colorHex: "#E9A86A", iconName: "briefcase.fill", keywords: ["deploy"], sortOrder: 1, modelKey: "work")
check(FolderRules.preview("job interview", draft: workLess, replacing: "Work", catalog: FolderSeed.all) == "Inbox", "preview uses the edited words, not the old ones")

check(FolderRules.removeMessage(tasks: 3, habits: 1).hasPrefix("3 tasks and 1 habit"), "remove message: \(FolderRules.removeMessage(tasks: 3, habits: 1))")
check(FolderRules.removeMessage(tasks: 1, habits: 0).hasPrefix("1 task in it"), "remove message singular")
check(FolderRules.removeMessage(tasks: 0, habits: 0) == Copy.folderRemoveEmpty, "remove message empty")
check(FolderRules.keywordCountText(1) == "1 word" && FolderRules.keywordCountText(5) == "5 words", "word counts")

// Catalog with a rename (Work → Job), a removal (Friends) and his own Gym folder.
let jobSeed = FolderSeed(name: "Job", colorHex: "#E9A86A", iconName: "briefcase.fill", keywords: ["interview", "deploy"], sortOrder: 1, modelKey: "work")
var custom = FolderSeed.all.filter { $0.name != "Work" && $0.name != "Friends" }
custom.append(jobSeed)
custom.append(gym)
FolderCatalog.set(custom)
check(FolderCatalog.current.map(\.name) == ["University", "Job", "Relationships", "Gym", "Inbox"], "catalog sorted: \(FolderCatalog.current.map(\.name))")
check(FolderCatalog.name(forModelKey: "work") == "Job", "model key follows rename")
check(FolderCatalog.name(forModelKey: "friends") == nil, "removed default has no key")
check(FolderCatalog.isOwnFolder("gym") && !FolderCatalog.isOwnFolder("Job"), "own folder vs renamed default")
check(FolderSeed.named("gym")?.colorHex == "#6FC2C4", "colours come from the catalog")
check(TextRules.classifyFolder("yoga before class", folders: FolderCatalog.current) == "University", "a tie goes to the folder higher in the list")
check(TextRules.classifyFolder("morning run", folders: FolderCatalog.current) == "Gym", "own folder by its words")

let gymRules = ParsedTaskData(title: "Morning run", duration: 1800, inferredFolder: "Gym", people: [])
let modelSaysWork = ModelDraft(title: "Morning run", folderKey: "work", people: [], dayOffset: -1, hour: -1, minute: 0)
check(ParseMerger.merge(rules: gymRules, draft: modelSaysWork, input: "morning run", now: now).inferredFolder == "Gym", "his own folder beats the model")
let noRules = ParsedTaskData(title: "Prep for interview", duration: 1800, inferredFolder: nil, people: [])
check(ParseMerger.merge(rules: noRules, draft: modelSaysWork, input: "prep for interview", now: now).inferredFolder == "Job", "model key lands in the renamed folder")
let modelSaysFriends = ModelDraft(title: "Hangout", folderKey: "friends", people: [], dayOffset: -1, hour: -1, minute: 0)
check(ParseMerger.merge(rules: ParsedTaskData(title: "Hangout", duration: 1800, inferredFolder: nil, people: []), draft: modelSaysFriends, input: "hangout", now: now).inferredFolder == nil, "removed default: model's key ignored")
FolderCatalog.set([])
check(FolderCatalog.current.count == FolderSeed.all.count, "empty catalog falls back to defaults")
FolderCatalog.reset()

// Older backups have no modelKey on folders.
let oldFolderJSON = ##"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Work","colorHex":"#E9A86A","iconName":"briefcase.fill","keywords":["job"],"sortOrder":1}"##
let oldFolder = try? JSONDecoder().decode(YapiBackup.FolderDTO.self, from: Data(oldFolderJSON.utf8))
check(oldFolder?.name == "Work" && oldFolder?.modelKey == nil, "old backup folder still decodes")

// Return after a gap (ReturnLogic): calendar days, ranking, resting
var retCal = Calendar(identifier: .gregorian)
retCal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
func retDate(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    retCal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}
let retMon2300 = retDate(7, 23)   // Monday 7 Dec 2026, 23:00 IST
let retWed0800 = retDate(9, 8)
let retMon0900 = retDate(7, 9)
let retTue2000 = retDate(8, 20)
check(!ReturnLogic.isReturn(lastEngaged: nil, now: retWed0800, calendar: retCal, minDays: 2), "return: no record of a visit gives no card")
check(ReturnLogic.isReturn(lastEngaged: retMon2300, now: retWed0800, calendar: retCal, minDays: 2), "return: Mon 23:00 to Wed 08:00 gives a card")
check(ReturnLogic.isReturn(lastEngaged: retMon2300, now: retDate(9, 1), calendar: retCal, minDays: 2), "return: Mon 23:00 to Wed 01:00 counts calendar days")
check(!ReturnLogic.isReturn(lastEngaged: retMon0900, now: retTue2000, calendar: retCal, minDays: 2), "return: Mon 09:00 to Tue 20:00 gives none")
check(!ReturnLogic.isReturn(lastEngaged: retWed0800, now: retMon2300, calendar: retCal, minDays: 2), "return: a visit later than now gives none")
check(ReturnLogic.isFirstEngagementOfDay(lastEngaged: retMon2300, now: retDate(8, 0, 5), calendar: retCal), "return: first visit after midnight is a new day")
check(!ReturnLogic.isFirstEngagementOfDay(lastEngaged: retMon0900, now: retMon2300, calendar: retCal), "return: same day is not a new day")

let retNow = retDate(9, 10)
let retDueToday = ReturnCandidate(id: UUID(), day: retDate(9, 0), hasPeople: true, lastTouchedAt: retDate(1, 12), returnCount: 0, createdAt: retDate(1, 12), now: retNow, calendar: retCal)
let retFresh = ReturnCandidate(id: UUID(), day: nil, hasPeople: false, lastTouchedAt: retDate(9, 9), returnCount: 0, createdAt: retDate(9, 9), now: retNow, calendar: retCal)
check(retDueToday.dayOffset == 0 && retFresh.dayOffset == nil, "return: day offsets \(String(describing: retDueToday.dayOffset))")
check(retDueToday.score > retFresh.score, "return: due today with a person outranks a fresh undated task")
var retMany: [ReturnCandidate] = [retFresh, retDueToday]
for i in 0..<6 {
    retMany.append(ReturnCandidate(id: UUID(), day: nil, hasPeople: i % 2 == 0, lastTouchedAt: retDate(2 + i, 9), returnCount: i, createdAt: retDate(2 + i, 9), now: retNow, calendar: retCal))
}
let retTop = ReturnLogic.top(retMany, max: 3)
check(retTop.count == 3, "return: top never gives more than 3 (\(retTop.count))")
check(retTop.first?.id == retDueToday.id, "return: due today with a person comes first")
check(ReturnLogic.top(retMany, max: 10).count == retMany.count, "return: top with room returns all")
check(ReturnLogic.top([], max: 3).isEmpty, "return: nothing open gives nothing")
let retTwinA = ReturnCandidate(id: UUID(), dayOffset: nil, hasPeople: false, daysSinceTouched: 3, returnCount: 0, createdAt: retDate(1, 9))
let retTwinB = ReturnCandidate(id: UUID(), dayOffset: nil, hasPeople: false, daysSinceTouched: 3, returnCount: 0, createdAt: retDate(2, 9))
check(ReturnLogic.top([retTwinA, retTwinB], max: 1).first?.id == retTwinB.id && ReturnLogic.top([retTwinB, retTwinA], max: 1).first?.id == retTwinB.id, "return: ties break on createdAt, whatever the input order")

let retTouched = retDate(1, 9)
let retLater = retTouched.addingTimeInterval(15 * 24 * 60 * 60)
check(ReturnLogic.shouldRest(lastTouched: retTouched, isDated: false, now: retLater, threshold: ReturnLogic.staleThreshold), "rest: undated task untouched 15 days rests")
check(!ReturnLogic.shouldRest(lastTouched: retTouched, isDated: true, now: retLater, threshold: ReturnLogic.staleThreshold), "rest: a dated task never rests")
check(!ReturnLogic.shouldRest(lastTouched: retTouched, isDated: false, now: retTouched.addingTimeInterval(13 * 24 * 60 * 60), threshold: ReturnLogic.staleThreshold), "rest: 13 days is not stale yet")

// FocusClock (menu bar focus line and launch recovery)
let fcStart = Date(timeIntervalSince1970: 1_800_000_000)
let fcPlanned: TimeInterval = 25 * 60
let fcMid = fcStart.addingTimeInterval(10 * 60)
check(FocusClock.remaining(start: fcStart, planned: fcPlanned, now: fcMid) == 15 * 60, "focus midway: 15 min left")
check(abs(FocusClock.fraction(start: fcStart, planned: fcPlanned, now: fcMid) - 0.6) < 0.0001, "focus midway: bar 60% full")
check(FocusClock.phase(start: fcStart, planned: fcPlanned, now: fcMid) == .running, "focus midway: running")
check(FocusClock.minutesLeft(start: fcStart, planned: fcPlanned, now: fcStart.addingTimeInterval(24 * 60 + 30)) == 1, "last 30s reads 1m left")
let fcPast = fcStart.addingTimeInterval(40 * 60)
check(FocusClock.remaining(start: fcStart, planned: fcPlanned, now: fcPast) == 0, "past planned: nothing left")
check(FocusClock.fraction(start: fcStart, planned: fcPlanned, now: fcPast) == 0, "past planned: bar empty")
check(FocusClock.phase(start: fcStart, planned: fcPlanned, now: fcPast) == .timeUp, "past planned: time up")
check(FocusClock.recover(start: fcStart, planned: fcPlanned, now: fcMid) == .resume, "relaunch 10 min into 25 resumes")
check(FocusClock.recover(start: fcStart, planned: fcPlanned, now: fcStart.addingTimeInterval(5 * 3600)) == .close(actualSeconds: 25 * 60), "relaunch 5 h later closes with 25 min")
let fcFuture = fcStart.addingTimeInterval(-10 * 60)
check(FocusClock.remaining(start: fcStart, planned: fcPlanned, now: fcFuture) == fcPlanned, "start in the future: remaining clamps to planned")
check(FocusClock.fraction(start: fcStart, planned: fcPlanned, now: fcFuture) == 1, "start in the future: bar full")
check(FocusClock.creditedSeconds(start: fcStart, planned: fcPlanned, now: fcFuture) == 0, "start in the future: credited time never negative")
check(FocusClock.extended(start: fcStart, planned: fcPlanned, now: fcPast, by: 5 * 60) == 45 * 60, "+5 after time up counts from now")
check(FocusClock.extended(start: fcStart, planned: fcPlanned, now: fcMid, by: 5 * 60) == 30 * 60, "+5 while running adds to the plan")
check(FocusClock.fraction(start: fcStart, planned: 0, now: fcMid) == 0 && FocusClock.phase(start: fcStart, planned: 0, now: fcMid) == .timeUp, "zero plan: empty bar, time up")
let fcCopy = [Copy.menuBarFocusLeft, Copy.menuBarFocusTimeUp, Copy.menuBarFocusTen].joined(separator: " ")
check(!fcCopy.contains("\u{2014}") && !fcCopy.contains("!"), "focus menu bar copy: no em dash or exclamation mark")
check(String(format: Copy.menuBarFocusLeft, 12) == "12m left", "minutes left copy")

// Timeline: draining bar and free gaps
var tlmCal = Calendar(identifier: .gregorian)
tlmCal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
let tlmDay = tlmCal.date(from: DateComponents(year: 2026, month: 12, day: 14))!
let tlmDayEnd = tlmCal.date(byAdding: .day, value: 1, to: tlmDay)!
func tlmAt(_ hour: Int, _ minute: Int = 0) -> Date {
    tlmCal.date(bySettingHour: hour, minute: minute, second: 0, of: tlmDay)!
}
let tlmStart = tlmAt(10)
let tlmBefore = TimelineMath.progress(start: tlmStart, duration: 3600, now: tlmAt(9, 30))
check(tlmBefore.phase == .upcoming && tlmBefore.fractionElapsed == 0 && tlmBefore.fractionLeft == 1, "before start: upcoming, nothing elapsed")
check(tlmBefore.minutesLeft == 60, "upcoming: full length left: \(tlmBefore.minutesLeft)")
let tlmHalf = TimelineMath.progress(start: tlmStart, duration: 3600, now: tlmAt(10, 30))
check(tlmHalf.phase == .current && abs(tlmHalf.fractionLeft - 0.5) < 0.0001 && abs(tlmHalf.fractionElapsed - 0.5) < 0.0001, "halfway: current, half left")
check(tlmHalf.minutesLeft == 30, "halfway: 30 minutes left: \(tlmHalf.minutesLeft)")
let tlmAtStart = TimelineMath.progress(start: tlmStart, duration: 3600, now: tlmStart)
check(tlmAtStart.phase == .current && tlmAtStart.fractionLeft == 1, "at start: current, all left")
let tlmAfter = TimelineMath.progress(start: tlmStart, duration: 3600, now: tlmAt(11, 5))
check(tlmAfter.phase == .past && tlmAfter.fractionLeft == 0 && tlmAfter.fractionElapsed == 1 && tlmAfter.minutesLeft == 0, "after end: past")
let tlmAtEnd = TimelineMath.progress(start: tlmStart, duration: 3600, now: tlmAt(11))
check(tlmAtEnd.phase == .past, "exactly at end: past")
let tlmZeroBefore = TimelineMath.progress(start: tlmStart, duration: 0, now: tlmAt(9))
let tlmZeroAt = TimelineMath.progress(start: tlmStart, duration: 0, now: tlmStart)
check(tlmZeroBefore.phase == .upcoming && tlmZeroBefore.minutesLeft == 0 && tlmZeroBefore.fractionLeft == 1, "zero duration before: upcoming")
check(tlmZeroAt.phase == .past && tlmZeroAt.fractionLeft == 0, "zero duration at start: past, never current")
let tlmPartial = TimelineMath.progress(start: tlmStart, duration: 3600, now: tlmStart.addingTimeInterval(61))
check(tlmPartial.minutesLeft == 59, "minutes left round up: \(tlmPartial.minutesLeft)")

let tlmBlocks = [
    TimelineMath.Span(start: tlmAt(10), end: tlmAt(11)),
    TimelineMath.Span(start: tlmAt(10, 30), end: tlmAt(12)), // overlaps the one above
    TimelineMath.Span(start: tlmAt(12, 10), end: tlmAt(13)), // 10 minute gap before it
    TimelineMath.Span(start: tlmAt(15), end: tlmAt(16)),
]
let tlmGaps = TimelineMath.freeGaps(blocks: tlmBlocks, dayStart: tlmDay, dayEnd: tlmDayEnd, now: tlmAt(9), minMinutes: 15)
check(tlmGaps.count == 3, "three gaps: \(tlmGaps.map { ($0.start, $0.end) })")
check(tlmGaps.first?.start == tlmAt(9) && tlmGaps.first?.end == tlmAt(10), "gaps start at now, not dayStart")
check(!tlmGaps.contains { $0.start < tlmAt(12) && $0.end > tlmAt(10) }, "overlapping blocks merge: no gap inside 10 to 12")
check(!tlmGaps.contains { $0.start == tlmAt(12) }, "10 minute gap dropped with minMinutes 15")
check(tlmGaps.count == 3 && tlmGaps[1].start == tlmAt(13) && tlmGaps[1].end == tlmAt(15), "gap from 13 to 15")
check(tlmGaps.last?.start == tlmAt(16) && tlmGaps.last?.end == tlmDayEnd, "last gap runs to day end")
check(zip(tlmGaps, tlmGaps.dropFirst()).allSatisfy { $0.0.start < $0.1.start }, "gaps sorted")
let tlmShuffled = TimelineMath.freeGaps(blocks: Array(tlmBlocks.reversed()), dayStart: tlmDay, dayEnd: tlmDayEnd, now: tlmAt(9), minMinutes: 15)
check(tlmShuffled == tlmGaps, "block order does not matter")
let tlmSmallGap = TimelineMath.freeGaps(blocks: tlmBlocks, dayStart: tlmDay, dayEnd: tlmDayEnd, now: tlmAt(9), minMinutes: 5)
check(tlmSmallGap.contains { $0.start == tlmAt(12) && $0.end == tlmAt(12, 10) }, "10 minute gap kept with minMinutes 5")
let tlmInside = TimelineMath.freeGaps(blocks: tlmBlocks, dayStart: tlmDay, dayEnd: tlmDayEnd, now: tlmAt(10, 45), minMinutes: 15)
check(tlmInside.first?.start == tlmAt(13), "during a block: next gap starts after the merged blocks")
let tlmEarlyDay = TimelineMath.freeGaps(blocks: tlmBlocks, dayStart: tlmDay, dayEnd: tlmDayEnd, now: tlmDay.addingTimeInterval(-3600), minMinutes: 15)
check(tlmEarlyDay.first?.start == tlmDay, "now before dayStart: gaps start at dayStart")
check(TimelineMath.freeGaps(blocks: tlmBlocks, dayStart: tlmDay, dayEnd: tlmDayEnd, now: tlmDayEnd, minMinutes: 15).isEmpty, "now at day end: no gaps")
check(TimelineMath.freeGaps(blocks: [], dayStart: tlmDay, dayEnd: tlmDayEnd, now: tlmAt(20), minMinutes: 15) == [TimelineMath.Span(start: tlmAt(20), end: tlmDayEnd)], "no blocks: free until day end")

// Companion pet: naps while you are away, greets once, rewards effort,
// a tally that only grows, and a small new behaviour each day
var petCal = Calendar(identifier: .gregorian)
petCal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
let petEvening = petCal.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 22, minute: 0))!
let petMorning = petCal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 8, minute: 30))!
let petLate = petCal.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 23, minute: 30))!
let petPastMidnight = petCal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 0, minute: 45))!
check(CompanionLogic.mood(lastSeen: petEvening, now: petEvening.addingTimeInterval(20 * 60), calendar: petCal) == .awake, "pet: 20 minutes away is awake")
check(CompanionLogic.mood(lastSeen: petEvening, now: petMorning, calendar: petCal) == .napping, "pet: overnight is napping")
check(CompanionLogic.mood(lastSeen: petMorning, now: petMorning.addingTimeInterval(4 * 3600), calendar: petCal) == .napping, "pet: a few hours away is napping")
check(CompanionLogic.mood(lastSeen: petLate, now: petPastMidnight, calendar: petCal) == .napping, "pet: past midnight after an hour is napping")
check(CompanionLogic.mood(lastSeen: petLate, now: petLate.addingTimeInterval(40 * 60), calendar: petCal) == .awake, "pet: a short gap across midnight is awake")
check(CompanionLogic.mood(lastSeen: nil, now: petMorning, calendar: petCal) == .awake, "pet: first launch is awake")
let petFirstVisit = CompanionLogic.visit(lastSeen: petEvening, now: petMorning, calendar: petCal)
let petNextVisit = CompanionLogic.visit(lastSeen: petMorning, now: petMorning.addingTimeInterval(5 * 60), calendar: petCal)
check(petFirstVisit == .greeting, "pet: greets on the first visit after a nap")
check(petNextVisit == .awake, "pet: no second greeting right after")
check(CompanionLogic.visit(lastSeen: petEvening, now: petEvening.addingTimeInterval(20 * 60), calendar: petCal) == .awake, "pet: no greeting after a short break")
let petHardPoints = CompanionLogic.effortPoints(isHard: true, returnCount: 3)
let petEasyPoints = CompanionLogic.effortPoints(isHard: false, returnCount: 0)
check(petHardPoints > petEasyPoints, "pet: hard task with 3 returns outweighs an easy one (\(petHardPoints) vs \(petEasyPoints))")
check(CompanionLogic.effortPoints(isHard: false, returnCount: -5) >= 0, "pet: effort never negative")
check(CompanionLogic.cheer(forEffort: petHardPoints) == .big && CompanionLogic.cheer(forEffort: petEasyPoints) == .small, "pet: bigger cheer for more effort")
var petTally = CompanionLogic.Tally()
var petNeverDown = true
for petStep in [1, 0, -3, 2, -1] {
    let petNext = petTally.addingDone(petStep).addingCameBack(petStep)
    if petNext.doneTotal < petTally.doneTotal || petNext.cameBackTotal < petTally.cameBackTotal { petNeverDown = false }
    petTally = petNext
}
check(petNeverDown && petTally.doneTotal == 3 && petTally.cameBackTotal == 3, "pet: tally never decreases (\(petTally))")
check(petTally.merged(with: CompanionLogic.Tally(doneTotal: 1, cameBackTotal: 10)) == CompanionLogic.Tally(doneTotal: 3, cameBackTotal: 10), "pet: merging keeps the larger counts")
check(CompanionLogic.tallyLine(CompanionLogic.Tally(doneTotal: 142, cameBackTotal: 37)) == "142 things done, came back 37 times", "pet: tally in plain words")
check(CompanionLogic.tallyLine(CompanionLogic.Tally(doneTotal: 1, cameBackTotal: 0)) == "1 thing done", "pet: one thing done")
check(CompanionLogic.tallyLine(CompanionLogic.Tally()) == nil, "pet: nothing shown at zero")
let petDay = CompanionLogic.dayIndex(for: petMorning, calendar: petCal)
check(petDay == CompanionLogic.dayIndex(for: petMorning.addingTimeInterval(12 * 3600), calendar: petCal), "pet: one local day, one index")
check(CompanionLogic.dayIndex(for: petPastMidnight, calendar: petCal) == CompanionLogic.dayIndex(for: petLate, calendar: petCal) + 1, "pet: midnight starts a new day")
check(CompanionLogic.novelty(seed: 42, dayIndex: CompanionLogic.dayIndex(for: petMorning, calendar: petCal)) == CompanionLogic.novelty(seed: 42, dayIndex: CompanionLogic.dayIndex(for: petMorning.addingTimeInterval(12 * 3600), calendar: petCal)), "pet: same behaviour all day")
var petAlwaysChanges = true
var petSeenBehaviours = Set<CompanionLogic.IdleBehaviour>()
for petD in petDay..<(petDay + 30) {
    if CompanionLogic.novelty(seed: 42, dayIndex: petD) == CompanionLogic.novelty(seed: 42, dayIndex: petD + 1) { petAlwaysChanges = false }
    petSeenBehaviours.insert(CompanionLogic.novelty(seed: 42, dayIndex: petD))
}
check(petAlwaysChanges, "pet: behaviour changes from day to day")
check(petSeenBehaviours.count >= 4, "pet: several behaviours over a month (\(petSeenBehaviours.count))")

// App cues for When / I'll plans
let cueApps = ["Xcode", "Safari"]
check(CueMatcher.appCue(fromCue: "I open Xcode", installedApps: cueApps) == "Xcode", "cue: I open Xcode")
check(CueMatcher.appCue(fromCue: "I open my laptop after lunch", installedApps: cueApps) == nil, "cue: laptop is not an app")
check(CueMatcher.appCue(fromCue: "I start the Notion app", installedApps: ["Xcode", "Notion"]) == "Notion", "cue: start the Notion app")
check(CueMatcher.appCue(fromCue: "switch to slack", installedApps: ["Safari", "Slack"]) == "Slack", "cue: switch to slack")
check(CueMatcher.appCue(fromCue: "I open Xcode after lunch", installedApps: cueApps) == "Xcode", "cue: app before a boundary word")
check(CueMatcher.appCue(fromCue: "I open Visual Studio Code", installedApps: ["Code", "Visual Studio Code"]) == "Visual Studio Code", "cue: longest name wins")
check(CueMatcher.appCue(fromCue: "I open Chrome", installedApps: ["Google Chrome"]) == "Google Chrome", "cue: part of an app name")
check(CueMatcher.appCue(fromCue: "I get home", installedApps: cueApps) == nil, "cue: no verb, no app")
check(CueMatcher.appCue(fromCue: "I open my laptop and check Safari", installedApps: cueApps) == nil, "cue: app after and is not the cue")
var cueCal = Calendar(identifier: .gregorian)
cueCal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
let cueTaskID = UUID()
let cueAfternoon = cueCal.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 15, minute: 0))!
let cueLate = cueCal.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 23, minute: 0))!
check(CueMatcher.shouldNudge(taskID: cueTaskID, firedToday: [], now: cueAfternoon, quietStartHour: 22, quietEndHour: 8, calendar: cueCal), "cue: nudge in the afternoon")
check(!CueMatcher.shouldNudge(taskID: cueTaskID, firedToday: [cueTaskID], now: cueAfternoon, quietStartHour: 22, quietEndHour: 8, calendar: cueCal), "cue: already fired today, no nudge")
check(!CueMatcher.shouldNudge(taskID: cueTaskID, firedToday: [], now: cueLate, quietStartHour: 22, quietEndHour: 8, calendar: cueCal), "cue: 23:00 is quiet hours, no nudge")
let cueToday = CueMatcher.dayKey(for: cueLate, calendar: cueCal)
check(cueToday == "2026-12-13", "cue: day key \(cueToday)")
check(CueMatcher.firedToday(storedDay: "2026-12-12", storedIDs: [cueTaskID.uuidString], today: cueToday).isEmpty, "cue: yesterday's list resets")
check(CueMatcher.firedToday(storedDay: cueToday, storedIDs: [cueTaskID.uuidString], today: cueToday) == [cueTaskID], "cue: today's list kept")

// HotkeyShortcut (capture shortcut in Settings)
do {
    let hkDefault = HotkeyShortcut.default
    check(hkDefault.keyCode == 49 && hkDefault.modifiers == 0x0100 | 0x0200, "hotkey: default is Space with cmd and shift")
    check(hkDefault.isValid, "hotkey: default is valid")
    check(hkDefault.display == "⇧⌘Space", "hotkey: default shows in Apple order (\(hkDefault.display))")

    let hkPlainLetter = HotkeyShortcut(keyCode: 0, modifiers: 0)
    check(hkPlainLetter.problem == .needsModifier, "hotkey: a plain letter is rejected")
    let hkShiftOnly = HotkeyShortcut(keyCode: 0, modifiers: HotkeyShortcut.shiftBit)
    check(hkShiftOnly.problem == .needsModifier, "hotkey: shift and a letter is rejected")
    check(HotkeyShortcut(keyCode: 40, modifiers: HotkeyShortcut.optionBit).isValid, "hotkey: option and K is fine")
    check(HotkeyShortcut(keyCode: 40, modifiers: HotkeyShortcut.controlBit).isValid, "hotkey: control and K is fine")
    check(HotkeyShortcut(keyCode: 55, modifiers: HotkeyShortcut.commandBit).problem == .modifierKeyOnly, "hotkey: the command key alone is rejected")
    check(HotkeyShortcut(keyCode: 53, modifiers: HotkeyShortcut.commandBit).problem == .reservedKey, "hotkey: Esc is kept for cancelling")
    check(HotkeyShortcut(keyCode: 0, modifiers: HotkeyShortcut.commandBit | 0x0001).problem == .unknown, "hotkey: unknown modifier bits are rejected")
    check(HotkeyShortcut(keyCode: 200, modifiers: HotkeyShortcut.commandBit).problem == .unknown, "hotkey: key code out of range is rejected")

    let hkAll = HotkeyShortcut(keyCode: 40, modifiers: HotkeyShortcut.allModifierBits)
    check(hkAll.display == "⌃⌥⇧⌘K", "hotkey: all four modifiers in Apple order (\(hkAll.display))")
    check(HotkeyShortcut(keyCode: 122, modifiers: HotkeyShortcut.controlBit | HotkeyShortcut.optionBit).display == "⌃⌥F1", "hotkey: F1 name")
    check(HotkeyShortcut.keyName(111) == "F12" && HotkeyShortcut.keyName(36) == "Return" && HotkeyShortcut.keyName(48) == "Tab", "hotkey: F12, Return, Tab names")
    check(HotkeyShortcut.keyName(123) == "←" && HotkeyShortcut.keyName(126) == "↑", "hotkey: arrow names")
    check(HotkeyShortcut.keyName(29) == "0" && HotkeyShortcut.keyName(25) == "9" && HotkeyShortcut.keyName(46) == "M", "hotkey: digit and letter names")
    check(HotkeyShortcut.keyName(110) == "Key 110", "hotkey: unknown key code gets a plain name")

    let hkMask = HotkeyShortcut.carbonModifiers(command: true, option: false, control: true, shift: true)
    check(hkMask == 0x0100 | 0x1000 | 0x0200, "hotkey: flags to Carbon bits")
    check(HotkeyShortcut.carbonModifiers(command: false, option: true, control: false, shift: false) == 0x0800, "hotkey: option bit")
    check(HotkeyShortcut.modifierDisplay(hkMask) == "⌃⇧⌘", "hotkey: Carbon bits to symbols")
    check(HotkeyShortcut.carbonModifiers(fromSymbols: "⌘⌃⇧") == hkMask, "hotkey: symbols to Carbon bits in any order")
    check(HotkeyShortcut.carbonModifiers(fromSymbols: HotkeyShortcut.modifierDisplay(HotkeyShortcut.allModifierBits)) == HotkeyShortcut.allModifierBits, "hotkey: symbols round trip")

    let hkPicked = HotkeyShortcut(keyCode: 40, modifiers: HotkeyShortcut.controlBit | HotkeyShortcut.optionBit)
    let hkPair = hkPicked.encoded
    check(HotkeyShortcut.decode(keyCode: hkPair.keyCode, modifiers: hkPair.modifiers) == hkPicked, "hotkey: encode then decode")
    check(HotkeyShortcut.decode(keyCode: nil, modifiers: nil) == hkDefault, "hotkey: nothing stored gives the default")
    check(HotkeyShortcut.decode(keyCode: 0, modifiers: 0) == hkDefault, "hotkey: a stored plain letter falls back to the default")

    let hkDefaults = UserDefaults(suiteName: "yapi-logic-hotkey-\(UUID().uuidString)")!
    check(HotkeyShortcut.load(from: hkDefaults) == hkDefault, "hotkey: empty defaults load the default")
    hkPicked.save(to: hkDefaults)
    check(hkDefaults.object(forKey: HotkeyShortcut.keyCodeKey) != nil && hkDefaults.object(forKey: HotkeyShortcut.modifiersKey) != nil, "hotkey: both numbers are stored")
    check(HotkeyShortcut.load(from: hkDefaults) == hkPicked, "hotkey: saved shortcut loads back")
    hkDefault.save(to: hkDefaults)
    check(hkDefaults.object(forKey: HotkeyShortcut.keyCodeKey) == nil && HotkeyShortcut.load(from: hkDefaults) == hkDefault, "hotkey: reset clears what was stored")
    hkDefaults.set(-5, forKey: HotkeyShortcut.keyCodeKey)
    hkDefaults.set(0x0100, forKey: HotkeyShortcut.modifiersKey)
    check(HotkeyShortcut.load(from: hkDefaults) == hkDefault, "hotkey: a broken stored value falls back to the default")

    let hkBanned = ["lazy", "wasted", "failed", "behind", "overdue", "should", "streak", "unproductive"]
    let hkCopy = [Copy.settingsCaptureShortcut, Copy.settingsCaptureShortcutChange, Copy.settingsCaptureShortcutReset,
                  Copy.settingsCaptureShortcutListening, Copy.settingsCaptureShortcutListeningHelp,
                  Copy.settingsCaptureShortcutInUse, Copy.captureHotkeyHintFormat]
    check(hkCopy.allSatisfy { line in !line.contains("—") && !line.contains("!") && !hkBanned.contains { line.lowercased().contains($0) } }, "hotkey: copy is calm (no em dash, no !, no guilt words)")
    check(Copy.captureHotkeyHintFormat.components(separatedBy: "%@").count == 2, "hotkey: hint has one place for the shortcut")
}

// Fixes from a review of today's merges (fx)
// Week grid: a block ending at or after midnight needs the 11 PM row.
var fxCal = Calendar(identifier: .gregorian)
fxCal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
let fxDay = fxCal.date(from: DateComponents(year: 2026, month: 12, day: 14))!
let fxNextDay = fxCal.date(byAdding: .day, value: 1, to: fxDay)!
func fxAt(_ h: Int, _ m: Int = 0) -> Date { fxCal.date(bySettingHour: h, minute: m, second: 0, of: fxDay)! }
check(CalendarEventLayout.hourRows(start: fxAt(23), end: fxNextDay, day: fxDay, calendar: fxCal) == 23...23, "23:00 to midnight needs row 23, not hour 0")
check(CalendarEventLayout.hourRows(start: fxAt(23, 30), end: fxNextDay.addingTimeInterval(3600), day: fxDay, calendar: fxCal) == 23...23, "late task past midnight needs row 23")
check(CalendarEventLayout.hourRows(start: fxAt(9), end: fxAt(10, 30), day: fxDay, calendar: fxCal) == 9...10, "same-day block keeps its hours")
check(CalendarEventLayout.hourRows(start: fxDay, end: fxAt(1), day: fxDay, calendar: fxCal) == 0...1, "block from midnight starts at row 0")
check(CalendarEventLayout.hourRows(start: fxAt(12), end: fxAt(12), day: fxDay, calendar: fxCal) == 12...12, "zero-length block keeps its hour")
let fxLateRows = [CalendarEventLayout.hourRows(start: fxAt(23), end: fxNextDay, day: fxDay, calendar: fxCal)]
check(CalendarEventLayout.visibleHours(fxLateRows) == 7...23, "grid stretches to 11 PM for a block ending at midnight")
check(CalendarEventLayout.visibleHours([]) == 7...22, "empty week keeps 7 AM to 11 PM")
check(CalendarEventLayout.visibleHours([5...6, 9...10]) == 5...22, "early block stretches the top")
check(CalendarEventLayout.visibleHours([0...23]) == 0...23, "never past 0...23")

// Learning: an open focus span never counts past its plan.
let fxStart = Date(timeIntervalSince1970: 1_800_000_000)
let fxForgotten = [DurationLearning.FocusSpan(start: fxStart, end: nil, seconds: 0, planned: 10 * 60)]
check(DurationLearning.focusSeconds(fxForgotten, since: nil, now: fxStart.addingTimeInterval(2 * 3600)) == 10 * 60, "forgotten 10 min session ticked 2 h later counts 10 min")
check(DurationLearning.focusSeconds(fxForgotten, since: nil, now: fxStart.addingTimeInterval(6 * 60)) == 6 * 60, "open session under its plan counts time so far")
check(DurationLearning.focusSeconds(fxForgotten, since: nil, now: fxStart.addingTimeInterval(5 * 3600)) == 10 * 60, "open session 5 h later still counts its plan")
check(DurationLearning.focusSeconds([DurationLearning.FocusSpan(start: fxStart, end: nil, seconds: 0)], since: nil, now: fxStart.addingTimeInterval(5 * 3600)) == 0, "open session with no plan, over 4 h: still skipped")

// Learning: a few seconds of focus don't beat the guess-to-tick time.
let fxGuess = fxAt(10)
check(DurationLearning.actualMinutes(guessedAt: fxGuess, completedAt: fxAt(10, 40), focusSeconds: 5, calendar: fxCal) == 40, "5 s of focus: guess-to-tick 40 min wins")
check(DurationLearning.actualMinutes(guessedAt: fxGuess, completedAt: fxAt(10, 40), focusSeconds: 59, calendar: fxCal) == 40, "59 s of focus: guess-to-tick wins")
check(DurationLearning.actualMinutes(guessedAt: fxGuess, completedAt: fxAt(10, 40), focusSeconds: 60, calendar: fxCal) == 1, "a full minute of focus wins")
check(DurationLearning.actualMinutes(guessedAt: nil, completedAt: fxAt(10, 40), focusSeconds: 5, calendar: fxCal) == nil, "5 s of focus, no guess: nothing recorded")

// Launch recovery: after a normal quit, credit only up to the quit.
let fxPlan: TimeInterval = 25 * 60
let fxNext = fxStart.addingTimeInterval(10 * 3600)
check(FocusClock.creditedSeconds(start: fxStart, planned: fxPlan, now: fxNext, quitAt: fxStart.addingTimeInterval(8 * 60)) == 8 * 60, "quit 8 min in, relaunch 10 h later: 8 min")
check(FocusClock.creditedSeconds(start: fxStart, planned: fxPlan, now: fxNext, quitAt: fxStart.addingTimeInterval(40 * 60)) == fxPlan, "quit after the plan: capped at plan")
check(FocusClock.creditedSeconds(start: fxStart, planned: fxPlan, now: fxNext, quitAt: fxStart.addingTimeInterval(-60)) == fxPlan, "quit before the session (crash): old rule")
check(FocusClock.creditedSeconds(start: fxStart, planned: fxPlan, now: fxNext, quitAt: nil) == fxPlan, "no quit time: old rule")
check(FocusClock.creditedSeconds(start: fxStart, planned: fxPlan, now: fxStart.addingTimeInterval(5 * 60), quitAt: fxStart.addingTimeInterval(20 * 60)) == 5 * 60, "quit time after now (clock change): never past now")

// Folder learning: corrections teach the folder guess
let flFolders = FolderSeed.all
let flGym = FolderSeed(name: "Gym", colorHex: "#7CC9A0", iconName: "dumbbell.fill", keywords: ["gym"], sortOrder: 4)
check(FolderLearning.key(for: flFolders[1]) == "m:work", "fl: default folder keyed by model key")
check(FolderLearning.key(for: flGym) == "n:gym", "fl: own folder keyed by name")
check(FolderLearning.key(forName: nil, folders: flFolders) == "m:inbox", "fl: nil folder is Inbox")
check(FolderLearning.key(forName: "Nowhere", folders: flFolders) == nil, "fl: unknown folder has no key")
let flWords = FolderLearning.words("Buy the groceries for it, tomorrow at 6pm! (10 eggs)", folders: flFolders)
check(flWords == ["buy", "groceries", "eggs"], "fl: stop words, short words, numbers and punctuation dropped (\(flWords))")
check(FolderLearning.words("call mom about the hackathon", folders: flFolders) == ["call"], "fl: folder keywords are not learned")
check(FolderLearning.words("groceries GROCERIES groceries", folders: flFolders) == ["groceries"], "fl: each word once")
check(FolderLearning.words("", folders: flFolders).isEmpty, "fl: empty title teaches nothing")
var flVotes: FolderLearning.Votes = [:]
flVotes = FolderLearning.record(title: "Buy groceries", folder: "Relationships", folders: flFolders, into: flVotes)
check(flVotes["groceries"]?["m:relationships"] == 1, "fl: one correction is one vote")
check(FolderLearning.suggest("groceries list", folders: flFolders, votes: flVotes) == nil, "fl: one vote is not enough")
flVotes = FolderLearning.record(title: "Groceries run", folder: "Relationships", folders: flFolders, into: flVotes)
check(FolderLearning.suggest("groceries list", folders: flFolders, votes: flVotes) == "Relationships", "fl: two votes suggest")
check(FolderLearning.guess("groceries list", folders: flFolders, votes: flVotes) == "Relationships", "fl: guess falls back to learned votes")
check(FolderLearning.guess("groceries for the hackathon", folders: flFolders, votes: flVotes) == "Friends", "fl: explicit keyword wins over learned votes")
check(FolderLearning.guess("submit groceries assignment", folders: flFolders, votes: flVotes) == "University", "fl: keyword folder kept even with votes")
let flTie: FolderLearning.Votes = ["plan": ["m:work": 2, "m:friends": 2]]
check(FolderLearning.suggest("plan it", folders: flFolders, votes: flTie) == nil, "fl: a tie suggests nothing")
let flNarrow: FolderLearning.Votes = ["plan": ["m:work": 3, "m:friends": 2]]
check(FolderLearning.suggest("plan it", folders: flFolders, votes: flNarrow) == nil, "fl: a narrow lead suggests nothing")
let flClear: FolderLearning.Votes = ["plan": ["m:work": 4, "m:friends": 2]]
check(FolderLearning.suggest("plan it", folders: flFolders, votes: flClear) == "Work", "fl: twice the runner up suggests")
let flSummed: FolderLearning.Votes = ["deck": ["m:work": 1], "slides": ["m:work": 1]]
check(FolderLearning.suggest("deck slides", folders: flFolders, votes: flSummed) == "Work", "fl: votes add up across words")
let flInbox: FolderLearning.Votes = ["misc": ["m:inbox": 5]]
check(FolderLearning.suggest("misc notes", folders: flFolders, votes: flInbox) == nil, "fl: a lead for Inbox suggests nothing")
let flGone: FolderLearning.Votes = ["treadmill": ["n:gym": 5]]
check(FolderLearning.suggest("treadmill", folders: flFolders, votes: flGone) == nil, "fl: votes for a removed folder are ignored")
check(FolderLearning.suggest("treadmill", folders: flFolders + [flGym], votes: flGone) == "Gym", "fl: votes for his own folder count while it exists")
let flMixed: FolderLearning.Votes = ["treadmill": ["n:gym": 9, "m:work": 2]]
check(FolderLearning.suggest("treadmill", folders: flFolders, votes: flMixed) == "Work", "fl: unknown keys don't count as runner up")
check(FolderLearning.record(title: "Buy groceries", folder: "Nowhere", folders: flFolders, into: [:]).isEmpty, "fl: no votes for a folder that doesn't exist")
var flCapped: FolderLearning.Votes = ["alpha": ["m:work": 5], "bravo": ["m:work": 1], "charlie": ["m:work": 2]]
flCapped = FolderLearning.record(title: "delta echo", folder: "Work", folders: flFolders, into: flCapped, cap: 3)
check(flCapped.count == 3, "fl: pruned to the cap (\(flCapped.count))")
check(flCapped["delta"] != nil && flCapped["echo"] != nil && flCapped["alpha"] != nil, "fl: least used words go first, new words stay (\(flCapped.keys.sorted()))")
var flMany: FolderLearning.Votes = [:]
let flLetters = Array("abcdefghijklmnopqrstuvwxyz")
for flI in 0..<(FolderLearning.maxWords + 40) {
    let flWord = "w\(flLetters[flI % 26])\(flLetters[(flI / 26) % 26])\(flLetters[(flI / 676) % 26])z"
    flMany = FolderLearning.record(title: flWord, folder: "Work", folders: flFolders, into: flMany)
}
check(flMany.count <= FolderLearning.maxWords, "fl: never more than \(FolderLearning.maxWords) words (\(flMany.count))")
check(FolderLearning.decode(FolderLearning.encode(flVotes)) == flVotes, "fl: JSON round trip")
check(FolderLearning.decode("not json").isEmpty && FolderLearning.decode(nil).isEmpty, "fl: unreadable text is empty, not a crash")
let flRenamed = FolderLearning.renamed(flGone, from: "n:gym", to: "n:fitness")
check(flRenamed["treadmill"]?["n:fitness"] == 5 && flRenamed["treadmill"]?["n:gym"] == nil, "fl: votes follow a renamed own folder")
check(FolderLearning.removing(flMixed, key: "n:gym")["treadmill"] == ["m:work": 2], "fl: removing a folder drops its votes")
check(FolderLearning.removing(flGone, key: "n:gym").isEmpty, "fl: words left with no votes go")
if let flDefaults = UserDefaults(suiteName: "yapi-logic-fl-\(UUID().uuidString)") {
    flDefaults.removeObject(forKey: FolderLearning.defaultsKey)
    FolderLearning.learn(title: "Buy groceries", chosen: "Work", guessed: "Work", folders: flFolders, defaults: flDefaults)
    check(FolderLearning.learnedCount(defaults: flDefaults) == 0, "fl: keeping the guess teaches nothing")
    FolderLearning.learn(title: "Buy groceries", chosen: "Relationships", guessed: nil, folders: flFolders, defaults: flDefaults)
    FolderLearning.learn(title: "groceries market", chosen: "Relationships", guessed: "Work", folders: flFolders, defaults: flDefaults)
    check(FolderLearning.learnedCount(defaults: flDefaults) == 3, "fl: learned words stored (\(FolderLearning.learnedCount(defaults: flDefaults)))")
    check(FolderLearning.guess("groceries", folders: flFolders, votes: FolderLearning.load(defaults: flDefaults)) == "Relationships", "fl: stored votes suggest")
    check(flDefaults.string(forKey: FolderLearning.defaultsKey)?.hasPrefix("{") == true, "fl: stored as JSON text")
    FolderLearning.forget(defaults: flDefaults)
    check(FolderLearning.learnedCount(defaults: flDefaults) == 0, "fl: forget clears it")
    flDefaults.removeObject(forKey: FolderLearning.defaultsKey)
} else {
    check(false, "fl: test defaults suite")
}
check(FolderLearning.summary(count: 2) == "Yapi has learned 2 words from your changes", "fl: settings line")
check(FolderLearning.summary(count: 1) == "Yapi has learned 1 word from your changes", "fl: one word")
check(FolderLearning.summary(count: 0) == Copy.folderLearningNone, "fl: nothing learned yet")

// Tomorrow's first thing (FirstThingLogic). Days in IST; 00:00 to 04:00 is still "tonight".
var ftCal = Calendar(identifier: .gregorian)
ftCal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
func ftDate(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, year: Int = 2026) -> Date {
    ftCal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}
func ftRow(_ now: Date, enabled: Bool = true, hour: Int = 20, picked: String? = nil, dismissed: String? = nil) -> Bool {
    FirstThingLogic.shouldShowEveningRow(enabled: enabled, eveningHour: hour, pickedForDay: picked, dismissedEvening: dismissed, now: now, calendar: ftCal)
}
let ftEve1959 = ftDate(12, 8, 19, 59)
let ftEve2000 = ftDate(12, 8, 20, 0)
let ftEve2100 = ftDate(12, 8, 21, 0)
let ftNight0030 = ftDate(12, 9, 0, 30)
let ftNight0359 = ftDate(12, 9, 3, 59)
let ftMorning0400 = ftDate(12, 9, 4, 0)
let ftDay1000 = ftDate(12, 9, 10, 0)
check(FirstThingLogic.dayString(ftDate(1, 5, 9, year: 2027), calendar: ftCal) == "2027-01-05", "first thing: day strings are zero padded")
check(!ftRow(ftEve1959), "first thing: no evening row at 7:59 PM")
check(ftRow(ftEve2000), "first thing: evening row at 8:00 PM")
check(!ftRow(ftEve2100, enabled: false), "first thing: off by default means no row")
check(!ftRow(ftEve2100, hour: 22) && ftRow(ftDate(12, 8, 22, 0), hour: 22), "first thing: a later evening hour waits until then")
check(!ftRow(ftDate(12, 8, 16, 59), hour: 3) && ftRow(ftDate(12, 8, 17, 0), hour: 3), "first thing: an hour outside 5 PM to 11 PM is kept to 5 PM")
check(!ftRow(ftDay1000) && !ftRow(ftMorning0400), "first thing: no row in the morning or day")
check(ftRow(ftNight0030), "first thing: 00:30 still counts as tonight, so the row can show")
check(FirstThingLogic.pickDayString(now: ftEve2100, calendar: ftCal) == "2026-12-09", "first thing: a 9 PM pick is for tomorrow")
check(FirstThingLogic.pickDayString(now: ftNight0030, calendar: ftCal) == "2026-12-09", "first thing: a 00:30 pick is for the same day")
check(FirstThingLogic.pickDayString(now: ftNight0359, calendar: ftCal) == "2026-12-09", "first thing: 03:59 is still the evening before")
check(FirstThingLogic.pickDayString(now: ftMorning0400, calendar: ftCal) == "2026-12-10", "first thing: from 04:00 a pick is for the next day")
check(FirstThingLogic.eveningString(now: ftNight0030, calendar: ftCal) == "2026-12-08", "first thing: 00:30 belongs to the evening before")
check(FirstThingLogic.pickDayString(now: ftDate(12, 31, 21), calendar: ftCal) == "2027-01-01", "first thing: New Year's Eve pick is for 1 Jan")
check(!ftRow(ftEve2100, picked: "2026-12-09") && !ftRow(ftNight0030, picked: "2026-12-09"), "first thing: row hides once tomorrow is picked, also after midnight")
check(ftRow(ftEve2100, picked: "2026-12-08"), "first thing: an old pick never blocks tonight's row")
check(!ftRow(ftEve2100, dismissed: "2026-12-08") && !ftRow(ftNight0030, dismissed: "2026-12-08"), "first thing: Not now hides it for the rest of the evening")
check(ftRow(ftDate(12, 9, 20, 0), dismissed: "2026-12-08"), "first thing: Not now is forgotten by the next evening")
check(!FirstThingLogic.isPickActive(forDay: "2026-12-09", taskIsOpen: true, now: ftEve2100, calendar: ftCal), "first thing: a pick for tomorrow is not shown tonight")
check(FirstThingLogic.isPickActive(forDay: "2026-12-09", taskIsOpen: true, now: ftDate(12, 9, 0, 0), calendar: ftCal), "first thing: active from midnight")
check(FirstThingLogic.isPickActive(forDay: FirstThingLogic.pickDayString(now: ftNight0030, calendar: ftCal), taskIsOpen: true, now: ftNight0030, calendar: ftCal), "first thing: a 00:30 pick is active right away")
check(FirstThingLogic.isPickActive(forDay: "2026-12-09", taskIsOpen: true, now: ftDate(12, 9, 23, 59), calendar: ftCal), "first thing: active until the day ends")
check(!FirstThingLogic.isPickActive(forDay: "2026-12-09", taskIsOpen: true, now: ftDate(12, 10, 0, 0), calendar: ftCal), "first thing: gone when the day rolls over")
check(!FirstThingLogic.isPickActive(forDay: "2026-12-09", taskIsOpen: false, now: ftDay1000, calendar: ftCal), "first thing: a done task is not shown")
check(!FirstThingLogic.isPickActive(forDay: nil, taskIsOpen: true, now: ftDay1000, calendar: ftCal) && !FirstThingLogic.isPickActive(forDay: "", taskIsOpen: true, now: ftDay1000, calendar: ftCal), "first thing: no pick shows nothing")
check(!FirstThingLogic.shouldClear(forDay: "2026-12-09", hasTaskID: true, taskIsOpen: true, now: ftEve2100, calendar: ftCal), "first thing: tonight's pick for tomorrow stays")
check(!FirstThingLogic.shouldClear(forDay: "2026-12-09", hasTaskID: true, taskIsOpen: true, now: ftDay1000, calendar: ftCal), "first thing: today's open pick stays")
check(FirstThingLogic.shouldClear(forDay: "2026-12-09", hasTaskID: true, taskIsOpen: false, now: ftDay1000, calendar: ftCal), "first thing: cleared after completion")
check(FirstThingLogic.shouldClear(forDay: "2026-12-09", hasTaskID: true, taskIsOpen: true, now: ftDate(12, 10, 0, 1), calendar: ftCal), "first thing: cleared when the day passes")
check(FirstThingLogic.shouldClear(forDay: "2026-12-31", hasTaskID: true, taskIsOpen: true, now: ftDate(1, 1, 9, year: 2027), calendar: ftCal), "first thing: cleared across the new year")
check(FirstThingLogic.shouldClear(forDay: nil, hasTaskID: true, taskIsOpen: true, now: ftDay1000, calendar: ftCal) && !FirstThingLogic.shouldClear(forDay: nil, hasTaskID: false, taskIsOpen: false, now: ftDay1000, calendar: ftCal), "first thing: a half-stored pick clears, nothing stored stays")
var ftUTC = Calendar(identifier: .gregorian)
ftUTC.timeZone = TimeZone(identifier: "UTC")!
let ftInstant = ISO8601DateFormatter().date(from: "2026-12-08T20:00:00Z")! // 01:30 IST on the 9th
check(FirstThingLogic.pickDayString(now: ftInstant, calendar: ftCal) == "2026-12-09" && FirstThingLogic.pickDayString(now: ftInstant, calendar: ftUTC) == "2026-12-09", "first thing: days follow the calendar passed in (IST late night, UTC evening)")
check(FirstThingLogic.eveningString(now: ftInstant, calendar: ftCal) == "2026-12-08" && FirstThingLogic.dayString(ftInstant, calendar: ftCal) == "2026-12-09", "first thing: IST 01:30 is the 9th, evening of the 8th")

let ftDone = FirstThingChoice(candidate: ReturnCandidate(id: UUID(), dayOffset: 0, hasPeople: true, daysSinceTouched: 0, returnCount: 4, createdAt: ftEve2000), completed: true)
let ftBest = FirstThingChoice(candidate: ReturnCandidate(id: UUID(), dayOffset: 0, hasPeople: true, daysSinceTouched: 1, returnCount: 0, createdAt: ftEve2000), completed: false)
var ftChoices: [FirstThingChoice] = [ftDone]
for i in 0..<4 {
    ftChoices.append(FirstThingChoice(candidate: ReturnCandidate(id: UUID(), dayOffset: nil, hasPeople: false, daysSinceTouched: i + 2, returnCount: 0, createdAt: ftDate(12, 1 + i, 9)), completed: false))
}
ftChoices.append(ftBest)
let ftPicked = FirstThingLogic.suggestions(ftChoices)
check(ftPicked.count == 3, "first thing: at most 3 suggestions (\(ftPicked.count))")
check(!ftPicked.contains(ftDone.candidate.id), "first thing: completed tasks are never suggested")
check(ftPicked.first == ftBest.candidate.id, "first thing: suggestions use the return ranking, best first")
check(FirstThingLogic.suggestions([]).isEmpty && FirstThingLogic.suggestions([ftDone]).isEmpty, "first thing: nothing open gives no suggestions")
check(FirstThingLogic.suggestions(ftChoices, max: 1) == [ftBest.candidate.id], "first thing: the limit is honoured")

// Get ready line (GetReadyLogic)
var grCal = Calendar(identifier: .gregorian)
grCal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
func grAt(_ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
    grCal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
}
func grEvent(_ title: String, _ start: Date, minutes: Int = 60, allDay: Bool = false) -> GetReadyLogic.Event {
    GetReadyLogic.Event(title: title, start: start, end: start.addingTimeInterval(TimeInterval(minutes * 60)), isAllDay: allDay)
}
func grAnchor(_ now: Date, _ events: [GetReadyLogic.Event], lead: Int = 10) -> GetReadyLogic.Anchor? {
    GetReadyLogic.anchor(now: now, events: events, getReadyMinutes: lead, calendar: grCal)
}
let grNow = grAt(14, 14, 0)
let grDentist = grEvent("Dentist", grAt(14, 15, 0))
let grFar = grAnchor(grNow, [grDentist])
check(grFar?.event == grDentist && grFar?.phase == .getReady(minutes: 50), "getready: 1h ahead with 10m lead is get ready in 50m (\(String(describing: grFar?.phase)))")
check(grFar.map(GetReadyLogic.line(for:)) == "Get ready for Dentist in 50m", "getready: line reads get ready for Dentist in 50m")
check(grAnchor(grNow, []) == nil, "getready: no events, no line")
check(grAnchor(grNow, [grEvent("Holiday", grAt(14, 14, 30), allDay: true)]) == nil, "getready: all-day event ignored")
check(grAnchor(grNow, [grEvent("Standup", grAt(14, 13, 30))]) == nil, "getready: started event ignored")
check(grAnchor(grAt(14, 15, 0), [grDentist]) == nil, "getready: nothing once it starts")
check(grAnchor(grNow, [grEvent("Standup", grAt(14, 13, 30)), grDentist])?.event == grDentist, "getready: started event skipped for the next one")
check(grAnchor(grNow, [grEvent("Late", grAt(14, 16, 1))]) == nil, "getready: beyond the 2 hour horizon ignored")
let grEdge = grAnchor(grNow, [grEvent("Edge", grAt(14, 16, 0))])
check(grEdge?.phase == .getReady(minutes: 110), "getready: exactly 2 hours ahead is included")
check(grEdge.map(GetReadyLogic.line(for:)) == "Get ready for Edge in 1h 50m", "getready: long waits read in hours and minutes")
let grAtPoint = grAnchor(grAt(14, 14, 50), [grDentist])
check(grAtPoint?.phase == .startsSoon(minutes: 10), "getready: switches to starts in exactly at the get ready point")
check(grAtPoint?.target == grDentist.start, "getready: after the switch it counts to the start")
let grJustBefore = grAnchor(grAt(14, 14, 49, 59), [grDentist])
check(grJustBefore?.phase == .getReady(minutes: 0), "getready: one second before the point is still get ready")
check(grJustBefore.map(GetReadyLogic.line(for:)) == "Time to get ready for Dentist", "getready: under a minute reads time to get ready, no 0m")
check(grAnchor(grAt(14, 14, 49), [grDentist])?.phase == .getReady(minutes: 1), "getready: one minute before the point")
let grSix = grAnchor(grAt(14, 14, 54), [grDentist])
check(grSix.map(GetReadyLogic.line(for:)) == "Dentist starts in 6m", "getready: line reads Dentist starts in 6m")
let grMoment = grAnchor(grAt(14, 14, 59, 30), [grDentist])
check(grMoment?.phase == .startsSoon(minutes: 0) && grMoment.map(GetReadyLogic.line(for:)) == "Dentist starts in a moment", "getready: under a minute to start reads in a moment")
check(!(grMoment.map(GetReadyLogic.line(for:)) ?? "").contains("0m"), "getready: never shows 0m")
let grClass = grEvent("Class", grAt(14, 14, 40))
let grTwo = grAnchor(grNow, [grDentist, grClass])
check(grTwo?.event == grClass && grTwo?.phase == .getReady(minutes: 30), "getready: two events picks the sooner")
check(grAnchor(grNow, [grDentist], lead: 0)?.phase == .startsSoon(minutes: 60), "getready: zero lead counts to the start")
check(grAnchor(grAt(14, 23, 0), [grEvent("Night bus", grAt(15, 0, 30))]) == nil, "getready: tomorrow's event after midnight ignored")
check(grAnchor(grAt(14, 23, 0), [grEvent("Late call", grAt(14, 23, 30), minutes: 90)])?.event.title == "Late call", "getready: event today that runs past midnight counts")
let grOrder = GetReadyLogic.Anchor(event: grDentist, phase: .getReady(minutes: 50), target: grAt(14, 14, 50))
check(GetReadyLogic.goesBeforeNext(grOrder, nextStart: nil), "getready: with no Next it takes the Next spot")
check(GetReadyLogic.goesBeforeNext(grOrder, nextStart: grAt(14, 14, 51)), "getready: above Next when it comes first")
check(!GetReadyLogic.goesBeforeNext(grOrder, nextStart: grAt(14, 14, 49)), "getready: below Next when Next comes first")
check(!GetReadyLogic.goesBeforeNext(grOrder, nextStart: grAt(14, 14, 50)), "getready: a tie keeps the task first")
check(GetReadyLogic.minuteChoices.contains(GetReadyLogic.defaultMinutes), "getready: default minutes is one of the choices")

// Capture shortcut: keys other apps type or edit with are not taken (hk2)
do {
    let hk2Cmd = HotkeyShortcut.commandBit
    let hk2Shift = HotkeyShortcut.shiftBit
    let hk2Opt = HotkeyShortcut.optionBit
    let hk2Ctrl = HotkeyShortcut.controlBit
    // ⌘V, ⌘C, ⌘Q, ⌘W, ⌘ and a digit, ⌘Tab, ⌘Delete, ⌘←, ⇧⌘Z
    let hk2CmdKeys: [(UInt32, String)] = [(9, "cmd V"), (8, "cmd C"), (12, "cmd Q"), (13, "cmd W"), (18, "cmd 1"),
                         (48, "cmd Tab"), (51, "cmd Delete"), (36, "cmd Return"), (123, "cmd left")]
    for (code, name) in hk2CmdKeys {
        check(!HotkeyShortcut.isAcceptable(keyCode: code, modifiers: hk2Cmd), "hk2: \(name) is not taken")
        check(HotkeyShortcut.clashesWithTyping(keyCode: code, modifiers: hk2Cmd), "hk2: \(name) clashes with typing")
    }
    check(!HotkeyShortcut.isAcceptable(keyCode: 6, modifiers: hk2Cmd | hk2Shift), "hk2: shift cmd Z is not taken")
    check(!HotkeyShortcut.isAcceptable(keyCode: 43, modifiers: hk2Cmd), "hk2: cmd comma is not taken")
    // ⌥ alone types a character: ⌥E, ⇧⌥K, ⌥2, ⌥Space.
    check(!HotkeyShortcut.isAcceptable(keyCode: 14, modifiers: hk2Opt), "hk2: option E is not taken")
    check(!HotkeyShortcut.isAcceptable(keyCode: 40, modifiers: hk2Opt | hk2Shift), "hk2: shift option K is not taken")
    check(!HotkeyShortcut.isAcceptable(keyCode: 19, modifiers: hk2Opt), "hk2: option 2 is not taken")
    check(!HotkeyShortcut.isAcceptable(keyCode: 49, modifiers: hk2Opt), "hk2: option Space is not taken")
    // Fine: the default, anything with ⌃, ⌥⌘ together, function keys.
    check(HotkeyShortcut.default.isAcceptable, "hk2: the default is still fine")
    check(HotkeyShortcut.isAcceptable(keyCode: 40, modifiers: hk2Ctrl | hk2Opt), "hk2: control option K is fine")
    check(HotkeyShortcut.isAcceptable(keyCode: 9, modifiers: hk2Ctrl | hk2Cmd), "hk2: control cmd V is fine")
    check(HotkeyShortcut.isAcceptable(keyCode: 40, modifiers: hk2Opt | hk2Cmd), "hk2: option cmd K is fine")
    check(HotkeyShortcut.isAcceptable(keyCode: 40, modifiers: hk2Ctrl), "hk2: control K is fine")
    check(HotkeyShortcut.isAcceptable(keyCode: 122, modifiers: hk2Cmd), "hk2: cmd F1 is fine")
    check(HotkeyShortcut.isAcceptable(keyCode: 122, modifiers: hk2Opt), "hk2: option F1 is fine")
    check(HotkeyShortcut.isAcceptable(keyCode: 49, modifiers: hk2Cmd | hk2Opt), "hk2: option cmd Space is fine")
    // The old rules still hold.
    check(!HotkeyShortcut.isAcceptable(keyCode: 0, modifiers: 0), "hk2: a plain letter is still not taken")
    check(!HotkeyShortcut.isAcceptable(keyCode: 53, modifiers: hk2Ctrl), "hk2: Esc is still kept for cancelling")
    check(HotkeyShortcut(keyCode: 9, modifiers: hk2Cmd).isAcceptable == HotkeyShortcut.isAcceptable(keyCode: 9, modifiers: hk2Cmd), "hk2: instance and static rule agree")
    // Every letter and digit with ⌘ alone is refused.
    let hk2Letters: [UInt32] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 31, 32, 34, 35, 37, 38, 40, 45, 46]
    let hk2Digits: [UInt32] = [18, 19, 20, 21, 22, 23, 25, 26, 28, 29]
    check((hk2Letters + hk2Digits).allSatisfy { !HotkeyShortcut.isAcceptable(keyCode: $0, modifiers: hk2Cmd) }, "hk2: no letter or digit with cmd alone")
    check((hk2Letters + hk2Digits).allSatisfy { HotkeyShortcut.isAcceptable(keyCode: $0, modifiers: hk2Cmd | hk2Ctrl) }, "hk2: every letter and digit is fine with control and cmd")
    // The note shown while recording is calm.
    let hk2Line = Copy.settingsCaptureShortcutTypingKey
    let hk2Banned = ["lazy", "wasted", "failed", "behind", "overdue", "should", "streak", "unproductive"]
    check(!hk2Line.isEmpty && !hk2Line.contains("—") && !hk2Line.contains("–") && !hk2Line.contains("!") && !hk2Banned.contains { hk2Line.lowercased().contains($0) }, "hk2: the typing note is calm")
}

// Fixes 3 (fx3): menu bar visit on every open, folder model keys, focus after undo
do {
    // A: onAppear and the window becoming key on the same open count once.
    let fx3Now = Date(timeIntervalSince1970: 1_800_000_000)
    check(MenuBarVisit.isNewOpen(lastCounted: nil, now: fx3Now), "fx3: first open counts")
    check(!MenuBarVisit.isNewOpen(lastCounted: fx3Now, now: fx3Now.addingTimeInterval(0.3)), "fx3: second signal of the same open is not a new visit")
    check(MenuBarVisit.isNewOpen(lastCounted: fx3Now, now: fx3Now.addingTimeInterval(MenuBarVisit.debounce)), "fx3: an open after the debounce counts")
    check(MenuBarVisit.isNewOpen(lastCounted: fx3Now, now: fx3Now.addingTimeInterval(3 * 3600)), "fx3: an open hours later counts")
    check(MenuBarVisit.isNewOpen(lastCounted: fx3Now, now: fx3Now.addingTimeInterval(-60)), "fx3: a clock set back never blocks a visit")

    // B: a folder named like a default takes its key only when it is free.
    check(FolderRules.modelKeyToGive(name: "Work", current: nil, takenKeys: []) == "work", "fx3: a new Work folder takes the free work key")
    check(FolderRules.modelKeyToGive(name: "  work ", current: nil, takenKeys: []) == "work", "fx3: any case and spacing")
    check(FolderRules.modelKeyToGive(name: "Work", current: nil, takenKeys: ["work"]) == nil, "fx3: never a key another folder has (renamed default)")
    check(FolderRules.modelKeyToGive(name: "Work", current: "work", takenKeys: ["work"]) == nil, "fx3: a folder with a key keeps it")
    check(FolderRules.modelKeyToGive(name: "Chores", current: nil, takenKeys: []) == nil, "fx3: his own name gets no key")
    // What he taught his own Work folder (by name) follows it to the key.
    let fx3Others = FolderSeed.all.filter { $0.name != "Work" }
    let fx3Own = FolderSeed(name: "Work", colorHex: "#E9A86A", iconName: "briefcase.fill", keywords: [], sortOrder: 1, modelKey: nil)
    var fx3Votes: FolderLearning.Votes = [:]
    for _ in 0..<2 {
        fx3Votes = FolderLearning.record(title: "Review deck slides", folder: "Work", folders: fx3Others + [fx3Own], into: fx3Votes)
    }
    check(FolderLearning.suggest("slides for review", folders: fx3Others + [fx3Own], votes: fx3Votes) == "Work", "fx3: own Work learned by name")
    let fx3Keyed = FolderSeed(name: "Work", colorHex: "#E9A86A", iconName: "briefcase.fill", keywords: [], sortOrder: 1,
                              modelKey: FolderRules.modelKeyToGive(name: fx3Own.name, current: nil, takenKeys: Set(fx3Others.compactMap(\.modelKey))))
    let fx3From = FolderLearning.key(for: fx3Own), fx3To = FolderLearning.key(for: fx3Keyed)
    check(fx3From == "n:work" && fx3To == "m:work", "fx3: key moves from name to model key")
    check(FolderLearning.suggest("slides for review", folders: fx3Others + [fx3Keyed], votes: fx3Votes) == nil, "fx3: without the move the votes would be stranded")
    let fx3Moved = FolderLearning.renamed(fx3Votes, from: fx3From, to: fx3To)
    check(FolderLearning.suggest("slides for review", folders: fx3Others + [fx3Keyed], votes: fx3Moved) == "Work", "fx3: moved votes still find Work")
    check(FolderLearning.suggest("slides for review", folders: fx3Others, votes: FolderLearning.removing(fx3Moved, key: fx3To)) == nil, "fx3: a removed folder's votes steer nothing")

    // D: Undo of a tick that ended a running session.
    check(FocusClock.canResumeAfterUndo(sessionGone: false, sessionOpen: false, otherRunning: false), "fx3: undo resumes the ended session")
    check(!FocusClock.canResumeAfterUndo(sessionGone: false, sessionOpen: false, otherRunning: true), "fx3: never two sessions at once")
    check(!FocusClock.canResumeAfterUndo(sessionGone: true, sessionOpen: false, otherRunning: false), "fx3: a deleted session stays gone")
    check(!FocusClock.canResumeAfterUndo(sessionGone: false, sessionOpen: true, otherRunning: false), "fx3: an open session is left alone")
}

// MARK: Saved tasks could not be opened (StoreFailureLogic)
do {
    let seFolder = "/Users/me/Library/Containers/com.yapi.Yapi/Data/Library/Application Support"
    let seStore = seFolder + "/default.store"
    check(StoreFailureLogic.itemToReveal(storePath: seStore, exists: { _ in true }) == seStore, "se: the store file is selected when it is there")
    check(StoreFailureLogic.itemToReveal(storePath: seStore, exists: { $0 == seFolder || $0 == "/" }) == seFolder, "se: a missing file shows its folder")
    check(StoreFailureLogic.itemToReveal(storePath: seStore, exists: { $0 == "/Users/me" || $0 == "/" }) == "/Users/me", "se: else the nearest folder that exists")
    check(StoreFailureLogic.itemToReveal(storePath: seStore, exists: { _ in false }) == "/", "se: nothing there, the top folder")
    check(StoreFailureLogic.itemToReveal(storePath: "", exists: { _ in true }) == "/", "se: an empty path never loops")
    var seAsked: [String] = []
    _ = StoreFailureLogic.itemToReveal(storePath: seStore, exists: { seAsked.append($0); return false })
    check(seAsked.first == seStore && seAsked.count < 20, "se: walks up a few steps and stops")

    check(StoreFailureLogic.details(localized: "The file couldn't be opened.", debug: "SwiftDataError(loadIssueModelContainer)")
          == "The file couldn't be opened.\nSwiftDataError(loadIssueModelContainer)", "se: both lines when the debug text adds something")
    check(StoreFailureLogic.details(localized: "  Same text \n", debug: "Same text") == "Same text", "se: no repeated line")
    check(StoreFailureLogic.details(localized: "", debug: "Only debug") == "Only debug", "se: debug text alone")
    check(StoreFailureLogic.details(localized: "Short", debug: "") == "Short", "se: localized text alone")
    let seLong = StoreFailureLogic.details(localized: String(repeating: "x", count: 2000), debug: "", limit: 100)
    check(seLong.count == 100 && seLong.hasSuffix("..."), "se: long text is cut to the limit")
}

// MARK: Menu bar window lines (MenuBarLines)
do {
    let mblFocus = UUID(), mblFirst = UUID(), mblNow = UUID(), mblNext = UUID(), mblLoose = UUID()
    let mblBase = Date(timeIntervalSince1970: 1_800_000_000)
    let mblSoon = mblBase.addingTimeInterval(10 * 60)
    let mblLater = mblBase.addingTimeInterval(40 * 60)

    // Focus, first thing, Next and Get ready all at once: three lines, the sooner of the last two.
    let mblAll = MenuBarLines.pick(.init(focusRunning: true, focusTaskID: mblFocus, nowID: mblNow,
                                         firstThingID: mblFirst, firstThingHasTinyStep: true, anyTimeID: mblLoose,
                                         nextID: mblNext, nextStart: mblLater, getReadyTarget: mblSoon))
    check(mblAll == [.focus, .firstThing(tinyStep: false, isNow: false), .getReady], "mbl: focus, first thing, then get ready when it comes first")
    let mblAllNextFirst = MenuBarLines.pick(.init(focusRunning: true, focusTaskID: mblFocus, firstThingID: mblFirst,
                                                  firstThingHasTinyStep: true, nextID: mblNext, nextStart: mblSoon, getReadyTarget: mblLater))
    check(mblAllNextFirst == [.focus, .firstThing(tinyStep: false, isNow: false), .next], "mbl: Next instead when it comes first")
    let mblTie = MenuBarLines.pick(.init(nextID: mblNext, nextStart: mblSoon, getReadyTarget: mblSoon))
    check(mblTie == [.next], "mbl: a tie keeps the task")
    check(mblAll.count <= MenuBarLines.maxLines, "mbl: never more than three lines")
    check(!mblAll.contains(.now), "mbl: a running session takes the Now line")

    // Focus on the first thing task: that line is dropped, and it is never Next either.
    let mblFocusFirst = MenuBarLines.pick(.init(focusRunning: true, focusTaskID: mblFirst, firstThingID: mblFirst,
                                                firstThingHasTinyStep: true, nextID: mblFirst, nextStart: mblLater))
    check(mblFocusFirst == [.focus], "mbl: focus on the first thing names it once")
    let mblFocusFirstNext = MenuBarLines.pick(.init(focusRunning: true, focusTaskID: mblFirst, firstThingID: mblFirst,
                                                    nextID: mblNext, nextStart: mblLater))
    check(mblFocusFirstNext == [.focus, .next], "mbl: focus on the first thing, then Next")
    let mblFocusNext = MenuBarLines.pick(.init(focusRunning: true, focusTaskID: mblNext, nextID: mblNext, nextStart: mblLater))
    check(mblFocusNext == [.focus], "mbl: the focused task is not Next as well")

    // Evening row showing: it is folded to its title and names no task, so
    // today's first thing keeps its line (fx4), still named once.
    let mblEvening = MenuBarLines.pick(.init(firstThingID: mblFirst, firstThingHasTinyStep: true,
                                             nextID: mblNext, nextStart: mblLater, eveningRowShowing: true))
    check(mblEvening == [.firstThing(tinyStep: true, isNow: false), .next], "mbl: evening row up, today's first thing still shows")
    let mblEveningNow = MenuBarLines.pick(.init(nowID: mblFirst, firstThingID: mblFirst, eveningRowShowing: true))
    check(mblEveningNow == [.firstThing(tinyStep: false, isNow: true)], "mbl: evening row up, a first thing timed now is one First thing line with time left")
    let mblEveningNext = MenuBarLines.pick(.init(firstThingID: mblFirst, nextID: mblFirst, nextStart: mblLater, eveningRowShowing: true))
    check(mblEveningNext == [.firstThing(tinyStep: false, isNow: false)], "mbl: evening row up, a timed first thing is not Next as well")
    let mblEveningLoose = MenuBarLines.pick(.init(firstThingID: mblFirst, anyTimeID: mblLoose, eveningRowShowing: true))
    check(mblEveningLoose == [.firstThing(tinyStep: false, isNow: false)], "mbl: evening row up, the first thing keeps line 1 over Any time")
    check(mblEvening == MenuBarLines.pick(.init(firstThingID: mblFirst, firstThingHasTinyStep: true,
                                                nextID: mblNext, nextStart: mblLater)),
          "mbl: the evening row changes no line")

    // No first thing: Any time takes line 1. With a first thing it does not show.
    let mblLooseOnly = MenuBarLines.pick(.init(anyTimeID: mblLoose, nextID: mblNext, nextStart: mblLater))
    check(mblLooseOnly == [.anyTime, .next], "mbl: no first thing, Any time shows")
    let mblLooseWithFirst = MenuBarLines.pick(.init(firstThingID: mblFirst, firstThingHasTinyStep: true, anyTimeID: mblLoose))
    check(mblLooseWithFirst == [.firstThing(tinyStep: true, isNow: false)], "mbl: a first thing keeps Any time out, with its tiny step on line 1")
    let mblFirstNoStep = MenuBarLines.pick(.init(firstThingID: mblFirst))
    check(mblFirstNoStep == [.firstThing(tinyStep: false, isNow: false)], "mbl: no tiny step when it has none")
    let mblNowLoose = MenuBarLines.pick(.init(nowID: mblNow, anyTimeID: mblLoose))
    check(mblNowLoose == [.now], "mbl: Any time only on line 1")

    // Only Get ready.
    check(MenuBarLines.pick(.init(getReadyTarget: mblSoon)) == [.getReady], "mbl: only get ready")
    check(MenuBarLines.pick(.init(nextID: mblNext, nextStart: mblLater)) == [.next], "mbl: only Next")
    check(MenuBarLines.pick(.init()).isEmpty, "mbl: nothing, no lines")

    // Now and First thing the same task: one line, labelled First thing, with time left and its tiny step.
    let mblSame = MenuBarLines.pick(.init(nowID: mblFirst, firstThingID: mblFirst, firstThingHasTinyStep: true,
                                          nextID: mblNext, nextStart: mblLater))
    check(mblSame == [.firstThing(tinyStep: true, isNow: true), .next], "mbl: Now and first thing the same task show once")
    let mblNowAndFirst = MenuBarLines.pick(.init(nowID: mblNow, firstThingID: mblFirst, firstThingHasTinyStep: true,
                                                 nextID: mblNext, nextStart: mblLater, getReadyTarget: mblSoon))
    check(mblNowAndFirst == [.now, .firstThing(tinyStep: false, isNow: false), .getReady], "mbl: tiny step only on line 1")
    let mblNextIsFirst = MenuBarLines.pick(.init(nowID: mblNow, firstThingID: mblFirst, nextID: mblFirst, nextStart: mblLater))
    check(mblNextIsFirst == [.now, .firstThing(tinyStep: false, isNow: false)], "mbl: the first thing is not Next as well")
}

// MARK: Fixes 4: came back counted once per session (ReturnCredit), launch shortcut (HotkeyShortcut.pickAtLaunch)
do {
    let fx4Session = UUID(), fx4Other = UUID()
    var fx4Credit = ReturnCredit()
    check(fx4Credit.countsReturn(endingSession: fx4Session), "fx4: a session ending for the first time counts as coming back")
    // Tick (counts), Undo lets it run on, then End: one return in all.
    var fx4Returns = 0
    if fx4Credit.countsReturn(endingSession: fx4Session) { fx4Returns += 1 }
    fx4Credit.noteResumed(fx4Session)
    if fx4Credit.countsReturn(endingSession: fx4Session) { fx4Returns += 1 }
    check(fx4Returns == 1, "fx4: tick, Undo, End counts coming back once")
    check(!fx4Credit.countsReturn(endingSession: fx4Session), "fx4: a ticked again resumed session does not count again either")
    check(fx4Credit.countsReturn(endingSession: fx4Other), "fx4: other sessions still count")
    fx4Credit.forgetAll()
    check(fx4Credit.counted.isEmpty && fx4Credit.countsReturn(endingSession: fx4Session), "fx4: Delete all forgets resumed sessions")

    let fx4Mine = HotkeyShortcut(keyCode: 40, modifiers: HotkeyShortcut.controlBit | HotkeyShortcut.optionBit) // ⌃⌥K
    let fx4Paste = HotkeyShortcut(keyCode: 9, modifiers: HotkeyShortcut.commandBit) // ⌘V
    let fx4Default = HotkeyShortcut.default
    var fx4Tried: [HotkeyShortcut] = []
    let fx4Saved = HotkeyShortcut.pickAtLaunch(saved: fx4Mine, register: { fx4Tried.append($0); return true })
    check(fx4Saved == fx4Mine && fx4Tried == [fx4Mine], "fx4: the saved shortcut when it registers")
    fx4Tried = []
    let fx4Fallback = HotkeyShortcut.pickAtLaunch(saved: fx4Mine, register: { fx4Tried.append($0); return $0 == fx4Default })
    check(fx4Fallback == fx4Default && fx4Tried == [fx4Mine, fx4Default], "fx4: the default when the saved one is taken")
    fx4Tried = []
    let fx4None = HotkeyShortcut.pickAtLaunch(saved: fx4Mine, register: { fx4Tried.append($0); return false })
    check(fx4None == nil && fx4Tried == [fx4Mine, fx4Default], "fx4: none when both are taken, so the menu shows no shortcut")
    fx4Tried = []
    let fx4DefaultTaken = HotkeyShortcut.pickAtLaunch(saved: fx4Default, register: { fx4Tried.append($0); return false })
    check(fx4DefaultTaken == nil && fx4Tried == [fx4Default], "fx4: the default is tried once")
    fx4Tried = []
    let fx4Typing = HotkeyShortcut.pickAtLaunch(saved: fx4Paste, register: { fx4Tried.append($0); return true })
    check(fx4Typing == fx4Default && fx4Tried == [fx4Default], "fx4: a typing key is never registered, the default is")
    let fx4TypingNone = HotkeyShortcut.pickAtLaunch(saved: fx4Paste, register: { _ in false })
    check(fx4TypingNone == nil, "fx4: a typing key and a taken default give none")
}

// MARK: Calm Today on open: calendar list below the river, return card repeats, one hello per return (TodayLogic, CompanionLogic.greetsOnReturn)
do {
    let tdNow = ISO8601DateFormatter().date(from: "2026-12-13T09:00:00Z")!
    func tdAt(_ minutes: Double) -> Date { tdNow.addingTimeInterval(minutes * 60) }
    let tdAllDay = TodayLogic.EventTime(start: tdAt(-540), end: tdAt(900), isAllDay: true)
    let tdEnded = TodayLogic.EventTime(start: tdAt(-120), end: tdAt(-60), isAllDay: false)
    let tdEndsNow = TodayLogic.EventTime(start: tdAt(-30), end: tdNow, isAllDay: false)
    let tdRunning = TodayLogic.EventTime(start: tdAt(-15), end: tdAt(15), isAllDay: false)
    let tdLater1 = TodayLogic.EventTime(start: tdAt(60), end: tdAt(90), isAllDay: false)
    let tdLater2 = TodayLogic.EventTime(start: tdAt(120), end: tdAt(150), isAllDay: false)
    let tdLater3 = TodayLogic.EventTime(start: tdAt(180), end: tdAt(210), isAllDay: false)

    let tdFew = TodayLogic.listedEvents([tdAllDay, tdEnded, tdRunning, tdLater1], now: tdNow, isToday: true)
    check(tdFew.shown == [0, 2, 3] && tdFew.more.isEmpty, "td: ended events leave today's list, all-day and running ones stay")
    let tdEdge = TodayLogic.listedEvents([tdEndsNow, tdLater1], now: tdNow, isToday: true)
    check(tdEdge.shown == [1], "td: an event ending right now counts as ended")
    let tdMany = TodayLogic.listedEvents([tdAllDay, tdEnded, tdRunning, tdLater1, tdLater2, tdLater3], now: tdNow, isToday: true)
    check(tdMany.shown == [0, 2, 3] && tdMany.more == [4, 5], "td: three shown in order, the rest fold under and N more")
    let tdOther = TodayLogic.listedEvents([tdEnded, tdEndsNow, tdLater1, tdLater2], now: tdNow, isToday: false)
    check(tdOther.shown == [0, 1, 2] && tdOther.more == [3], "td: another day keeps ended events, still three at most")
    let tdNone = TodayLogic.listedEvents([tdEnded], now: tdNow, isToday: true)
    check(tdNone.shown.isEmpty && tdNone.more.isEmpty, "td: only ended events means no section")
    check(TodayLogic.listedEvents([], now: tdNow, isToday: true).shown.isEmpty, "td: no events, nothing listed")
    let tdAllDays = TodayLogic.listedEvents([tdAllDay, tdAllDay, tdAllDay, tdAllDay], now: tdNow, isToday: true)
    check(tdAllDays.shown.count == 3 && tdAllDays.more.count == 1, "td: all-day events are capped too")
    check(TodayLogic.maxListedEvents == 3, "td: the cap is three")

    let tdA = UUID(), tdB = UUID(), tdC = UUID(), tdD = UUID(), tdE = UUID()
    let tdOff = TodayLogic.anyTimeSections(slipped: [tdA, tdB], anyTime: [tdC, tdD], id: { $0 },
                                           returnCardIDs: [tdA, tdC], cardShowing: false)
    check(tdOff.open == [tdA, tdB, tdC, tdD] && tdOff.earlierDays.isEmpty, "td: without the card, earlier days come first in Any time as before")
    let tdOn = TodayLogic.anyTimeSections(slipped: [tdA, tdB], anyTime: [tdC, tdD, tdE], id: { $0 },
                                          returnCardIDs: [tdA, tdC], cardShowing: true)
    check(tdOn.open == [tdD, tdE], "td: with the card, its tasks leave Any time and earlier days move out")
    check(tdOn.earlierDays == [tdB], "td: with the card, earlier days fold away without the card's own tasks")
    let tdAll = TodayLogic.anyTimeSections(slipped: [tdA], anyTime: [tdC], id: { $0 },
                                           returnCardIDs: [tdA, tdC], cardShowing: true)
    check(tdAll.open.isEmpty && tdAll.earlierDays.isEmpty, "td: every task on the card means nothing listed twice")
    let tdNoCard = TodayLogic.anyTimeSections(slipped: [tdB], anyTime: [tdD], id: { $0 },
                                              returnCardIDs: [], cardShowing: true)
    check(tdNoCard.open == [tdD] && tdNoCard.earlierDays == [tdB], "td: an empty card leaves out nothing")

    check(CompanionLogic.greetsOnReturn(lastGreeting: nil, greetingUnderway: false, now: tdNow), "td: the first return says hello")
    check(!CompanionLogic.greetsOnReturn(lastGreeting: nil, greetingUnderway: true, now: tdNow), "td: a hello already on its way is not doubled")
    check(!CompanionLogic.greetsOnReturn(lastGreeting: tdAt(-1), greetingUnderway: false, now: tdNow), "td: opening Today again soon after says nothing new")
    check(!CompanionLogic.greetsOnReturn(lastGreeting: tdAt(-179), greetingUnderway: false, now: tdNow), "td: within a nap's length of the last hello, no second one")
    check(CompanionLogic.greetsOnReturn(lastGreeting: tdAt(-180), greetingUnderway: false, now: tdNow), "td: a nap's length later it may greet again")
}

// MARK: Today keeps its header and the welcome back card in view (TodayLogic.scrollTarget, noTimedEventsListed)
do {
    func tfTarget(_ trigger: TodayLogic.ScrollTrigger, today: Bool = true, card: Bool = false,
                  first: Bool = false, earlier: Bool = true) -> TodayLogic.ScrollTarget {
        TodayLogic.scrollTarget(trigger, viewingToday: today, cardShowing: card,
                                firstThingShowing: first, hasEarlierBlocks: earlier)
    }
    check(tfTarget(.opened) == .now, "tf: opening Today with earlier blocks goes to the Now line")
    check(tfTarget(.opened, earlier: false) == .stay, "tf: no earlier blocks, Today opens as it is")
    check(tfTarget(.opened, first: true) == .stay, "tf: the first thing card keeps Today at the top on open")
    check(tfTarget(.opened, card: true) == .stay, "tf: the welcome back card keeps Today at the top on open")
    check(tfTarget(.opened, today: false) == .stay, "tf: another day never scrolls")
    check(tfTarget(.dayArrow) == .stay, "tf: a day arrow onto today leaves the header under the pointer")
    check(tfTarget(.dayArrow, today: false) == .stay, "tf: a day arrow to another day does not scroll")
    check(tfTarget(.backToToday) == .now, "tf: Back to today goes to the Now line")
    check(tfTarget(.backToToday, earlier: false) == .top, "tf: Back to today with nothing earlier goes to the top")
    check(tfTarget(.backToToday, card: true) == .top, "tf: Back to today with the card showing goes to the card")
    check(tfTarget(.cardShown) == .top, "tf: a welcome back card that appears is scrolled into view")
    check(tfTarget(.cardShown, today: false) == .stay, "tf: on another day the card is not shown, so no scroll")
    check(tfTarget(.cardClosed) == .now, "tf: Continue goes back to the Now line")
    check(tfTarget(.cardClosed, first: true) == .top, "tf: Continue with a first thing stays on the first thing")
    check(tfTarget(.cardClosed, earlier: false) == .top, "tf: Continue with nothing earlier stays at the top")
    check(TodayLogic.nowLineAnchorY > 0 && TodayLogic.nowLineAnchorY < 0.5, "tf: the Now line sits in the upper part, below the header")

    let tfNow = ISO8601DateFormatter().date(from: "2026-12-13T09:00:00Z")!
    func tfAt(_ minutes: Double) -> Date { tfNow.addingTimeInterval(minutes * 60) }
    let tfEnded = TodayLogic.EventTime(start: tfAt(-120), end: tfAt(-60), isAllDay: false)
    let tfLater = TodayLogic.EventTime(start: tfAt(60), end: tfAt(90), isAllDay: false)
    let tfRunning = TodayLogic.EventTime(start: tfAt(-15), end: tfAt(15), isAllDay: false)
    let tfAllDay = TodayLogic.EventTime(start: tfAt(-540), end: tfAt(900), isAllDay: true)
    check(TodayLogic.noTimedEventsListed([tfEnded], now: tfNow, isToday: true), "tf: only ended events today, the nothing timed line shows")
    check(TodayLogic.noTimedEventsListed([tfEnded, tfAllDay], now: tfNow, isToday: true), "tf: an all-day event has no time, the line still shows")
    check(!TodayLogic.noTimedEventsListed([tfEnded, tfLater], now: tfNow, isToday: true), "tf: a timed event still to come hides the line")
    check(!TodayLogic.noTimedEventsListed([tfRunning], now: tfNow, isToday: true), "tf: a running event hides the line")
    check(!TodayLogic.noTimedEventsListed([tfAllDay, tfAllDay, tfAllDay, tfLater], now: tfNow, isToday: true), "tf: a timed event folded under and N more still counts")
    check(TodayLogic.noTimedEventsListed([], now: tfNow, isToday: true), "tf: no events, the line shows")
    check(!TodayLogic.noTimedEventsListed([tfEnded], now: tfNow, isToday: false), "tf: another day lists its ended events, so they count")
}

// RuleBasedParser: the real capture parser (macOS only, it needs NaturalLanguage).
// NSDataDetector reads "5pm" and "tomorrow" against the real clock and takes no
// reference date, so `now` is set to a fixed hour of the real today rather than a
// fixed calendar date. TZ is Asia/Kolkata (run.sh), and the parser uses Calendar.current.
#if canImport(NaturalLanguage)
do {
    let rbpParser = RuleBasedParser(folders: FolderSeed.all)
    let rbpCal = Calendar.current
    let rbpToday = rbpCal.startOfDay(for: Date())
    let rbpTomorrow = rbpCal.date(byAdding: .day, value: 1, to: rbpToday)!
    func rbpAt(_ hour: Int, _ minute: Int = 0, on day: Date) -> Date {
        rbpCal.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }
    let rbpMorning = rbpAt(9, on: rbpToday)
    let rbpNight = rbpAt(21, on: rbpToday)

    // A time later today stays today.
    let rbpLater = rbpParser.parseNow("call mom at 5pm", now: rbpMorning)
    check(rbpLater.scheduledDate == rbpToday, "parser: 5pm typed at 9 AM stays today")
    check(rbpLater.scheduledTime == rbpAt(17, on: rbpToday), "parser: 5pm typed at 9 AM is 17:00 today")
    check(rbpLater.title == "Call mom", "parser: the time is taken out of the title")
    check(rbpLater.inferredFolder == "Relationships", "parser: call mom goes to Relationships")
    check(rbpLater.duration == 15 * 60 && !rbpLater.durationWasStated, "parser: a call gets the 15 minute default")

    // "call mom at 5pm" typed at 9 PM means tomorrow.
    let rbpLate = rbpParser.parseNow("call mom at 5pm", now: rbpNight)
    check(rbpLate.scheduledDate == rbpTomorrow, "parser: 5pm typed at 9 PM lands on tomorrow")
    check(rbpLate.scheduledTime == rbpAt(17, on: rbpTomorrow), "parser: 5pm typed at 9 PM is 17:00 tomorrow")
    check(rbpLate.title == "Call mom", "parser: title is the same when the time moves to tomorrow")

    // A stated day is kept, even when the hour has passed.
    let rbpSaidToday = rbpParser.parseNow("call mom today at 5pm", now: rbpNight)
    check(rbpSaidToday.scheduledDate == rbpToday, "parser: today at 5pm typed at 9 PM stays today")

    // The date words leave the title.
    let rbpTmrw = rbpParser.parseNow("remind me to call mom tomorrow at 6pm", now: rbpMorning)
    check(rbpTmrw.title == "Call mom", "parser: filler and date words leave the title")
    check(rbpTmrw.scheduledDate == rbpTomorrow, "parser: tomorrow at 6pm is tomorrow")
    check(rbpTmrw.scheduledTime == rbpAt(18, on: rbpTomorrow), "parser: tomorrow at 6pm is 18:00")

    // A stated duration is read before the date and leaves the title too.
    let rbpStudy = rbpParser.parseNow("study for 2 hours tomorrow", now: rbpMorning)
    check(rbpStudy.title == "Study", "parser: duration and day leave the title")
    check(rbpStudy.durationWasStated && rbpStudy.duration == TextRules.withBuffer(7200), "parser: for 2 hours is stated, with buffer")
    check(rbpStudy.scheduledDate == rbpTomorrow && rbpStudy.scheduledTime == nil, "parser: a day with no time has no time")

    // A plain task gets no day and no time.
    let rbpPlain = rbpParser.parseNow("buy milk", now: rbpMorning)
    check(rbpPlain.title == "Buy milk", "parser: plain task keeps its words")
    check(rbpPlain.scheduledDate == nil && rbpPlain.scheduledTime == nil, "parser: plain task has no day or time")
    check(rbpParser.parseNow("   ", now: rbpMorning).title.isEmpty, "parser: blank input is an empty title")

    // A part of day alone sets its default hour today.
    let rbpEvening = rbpParser.parseNow("water the plants this evening", now: rbpMorning)
    check(rbpEvening.scheduledDate == rbpToday, "parser: this evening is today")
    check(rbpEvening.scheduledTime == rbpAt(18, on: rbpToday), "parser: this evening is 18:00")
}
#endif

print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
