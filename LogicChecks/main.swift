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
print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
