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

print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
