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
print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
