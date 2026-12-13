# Checking v2 on a Mac

PRs #3 to #25 were written without a Mac. CI already compiles the app and runs
the logic checks, so this list is only what a person has to see and click.
Each line is one action, then what should happen, then the PR it comes from.
Where a later PR changed an earlier one, only the newer behaviour is listed.

## Before you start

1. Build from `yapi-v2` in Xcode 16 or later (scheme Yapi, My Mac, ⌘R), as in the README.
2. Back up first. Quit Yapi, then copy these aside:
   - `~/Library/Containers/com.yapi.Yapi/Data/Library/Application Support/` (the task store `default.store` with its `-shm` and `-wal` files, journal audio, earlier backups)
   - `~/Library/Containers/com.yapi.Yapi/Data/Library/Preferences/com.yapi.Yapi.plist` (settings, capture shortcut, pet tally)

   Also export one with Settings > Move to a new Mac > Export backup.
3. Steps that change or delete data start with "On test data". Do those in a
   separate macOS user account, or on a copy you can put back.
4. `defaults` commands below use the app's own container path, since Yapi is
   sandboxed. Quit Yapi before running one, then open it again.

Bundle id: `com.yapi.Yapi`.

## 1. First 10 minutes

- [ ] Launch the new build over your existing data: the menu bar item appears, no main window opens, no crash or error message. (#3, #10, #22)
- [ ] Open Today, List, Habits, Calendar and Journal: every task, habit and journal note you had is there, each in the same folder as before. (#3, #10)
- [ ] Settings > Folders: all your folders are listed in order, Inbox last. (#3)
- [ ] In Safari or Finder, press ⇧⌘Space, type "call mum tomorrow 5pm", press Return: the capture bar opens, closes on save, and the task is in Today. (#12)
- [ ] Settings > General > Capture shortcut > Change, press ⌘V: nothing is saved and "Apps use that one for typing. Add another key like ⌃ or ⌥." shows. Press ⌃⌥K: saved, and it opens capture from another app. Press Reset: back to ⇧⌘Space. (#12, #19)
- [ ] Open the menu bar window: it is 260 pt wide, shows at most three task lines, names no task twice, and the Speak row shows the current shortcut. (#19, #23)
- [ ] Hover a task line and press "10 min on this": a focus line comes first with "10m left" and a thin bar that drains. (#8, #23)
- [ ] With that session running, quit Yapi (the power button at the bottom of the menu bar window) and open it again within a few minutes: the focus line is back with the right time left. (#8, #16)
- [ ] Today: the current block has a thin draining bar, and a line under the Now line says "Free until ..." or "Free from ... to ...". (#9)
- [ ] Calendar, Week: your Mac Calendar events show as lighter blocks with a calendar icon, and no new permission prompt appears. (#5)
- [ ] Open and close the menu bar window a few times: the main window never opens by itself. (#21, #23)
- [ ] On test data: start "10 min on this", then Settings > Your data > Delete all data: no crash, the focus line and the pet tally are gone. (#16, #19)

## 2. Launch and data

- [ ] Launch over your existing store: tasks, habits, journal, folders and people are all there, nothing renamed or emptied. (#3, #10)
- [ ] The pet tally ("N things done, came back N times") is at least the number of tasks you had already finished. (#10)
- [ ] With "Open Yapi when I log in" on, log out and back in: Yapi starts in the menu bar only, no window opens. (#6)
- [ ] On test data: quit Yapi, in the Application Support folder above replace `default.store` with `printf 'not a database' > default.store`, remove `default.store-shm` and `default.store-wal`, launch: one message "Yapi couldn't open your saved tasks", no menu bar item, no main window, ⇧⌘Space does nothing. (#22)
- [ ] On that message, press "Show the file": Finder selects `default.store` and the message stays. Click Yapi's Dock icon: the message is back. The details line can be selected and copied. (#22)
- [ ] While the message shows, run `open yapi://capture`: nothing opens. (#22)
- [ ] Press Quit (or Esc): Yapi quits, the test file and the folder are unchanged. (#22)
- [ ] Put the backed-up files back and launch: every task is there, the menu bar item and the shortcut work. (#22)
- [ ] On test data: right click a task > Thought check..., fill in all three and Save, open Journal > Notes: under "Thought checks" it shows the time, the task, the worry, the kinder version and the smallest step. VoiceOver reads the row as one; right click > Delete thought check removes it with no crash, and the section goes when none are left. (thought checks PR)

## 3. Capture and shortcut

- [ ] In another app, press ⇧⌘Space: the capture bar opens. (#12)
- [ ] Settings > General > Capture shortcut > Change, press ⌘V, then ⌥E: neither is saved, the typing note shows, it keeps listening. (#19)
- [ ] Change, press a plain letter: nothing changes and it keeps listening. Press Esc: it stops and the old shortcut still works. (#12)
- [ ] Change, press ⌃⌥K: saved, the note goes, the row, the menu bar Speak row and the Quick capture hints show ⌃⌥K. ⌃⌥K opens capture in Safari and Finder, ⇧⌘Space no longer does, ⌘V still pastes everywhere. (#12, #19)
- [ ] Change, then click another app before pressing a key: recording stops and the old shortcut opens capture again. (#19)
- [ ] Change, press ⌘Space (held by Spotlight): "That shortcut is in use. Kept the old one." and the old shortcut still works. (#12)
- [ ] With ⌃⌥K set, quit and reopen Yapi: ⌃⌥K still works. (#12)
- [ ] Reset: the row and the Speak row show ⇧⌘Space and it works from another app. (#12, #19)
- [ ] On test data: quit Yapi, run `defaults write ~/Library/Containers/com.yapi.Yapi/Data/Library/Preferences/com.yapi.Yapi yapi.hotkey.keyCode -int 9` and the same with `yapi.hotkey.modifiers -int 256` (⌘V), launch: ⌘V still pastes, ⇧⌘Space opens capture, the menu bar shows ⇧⌘Space. (#19)
- [ ] On test data: give another app ⇧⌘Space as its shortcut, set Yapi's shortcut to ⌘V the same way, launch Yapi: the Speak row shows no shortcut and Settings shows "None". Change to ⌃⌥K: it works and both rows show it. (#25)
- [ ] On test data: capture "I finished <task>", delete that task in Today (right click, Delete), then press Undo last capture in the menu bar: no crash, and the row goes. Same with "skip <habit> today" and Delete habit. (#26)

## 4. Menu bar window

- [ ] Light and dark mode: the window stays 260 pt wide, long titles truncate, the time left stays visible. (#8, #15, #17)
- [ ] Turn on Tomorrow's first thing and Get ready. Pick a first thing with a tiny step for today, add a timed task later today and a calendar event within two hours, open the menu bar: First thing with its tiny step, then the sooner of Get ready and Next, never both. (#23)
- [ ] Start "10 min on this" on another task: focus line first, First thing second without its tiny step, then one of Get ready or Next. Never more than three lines. (#23)
- [ ] Start "10 min on this" on the first thing itself: the First thing line goes, and the focus line shows its tiny step as the intent. (#23)
- [ ] Make the first thing a task timed right now: one First thing line with time left and its bar, no separate Now line. (#23)
- [ ] With no first thing and an untimed task captured today: Any time on line 1, Next below it. (#23)
- [ ] Quit Yapi, run `defaults write ~/Library/Containers/com.yapi.Yapi/Data/Library/Preferences/com.yapi.Yapi yapi.lastOpened -date "<three days ago, e.g. 2026-12-10 09:00:00 +0000>"`, launch and open the menu bar: the header says "Welcome back" in place of the date, hover shows "Welcome back. Good to see you.", no extra line. (#6, #23)
- [ ] Click the Today door: the return card shows at most three things, none labelled overdue. Press Continue: the menu bar header shows the date again. (#6, #23)
- [ ] With Yapi running, open and close the menu bar, set `yapi.lastOpened` three days back again, open it a second time: "Welcome back" shows on this second open. (#21)
- [ ] Open and close the menu bar quickly a few times: no extra pet hellos, the main window never opens. (#21)

## 5. Day and timeline

- [ ] Today with a timed block running: a thin bar beside the row shrinks as time runs out, soft colour, never red, the "23m left" digits are quieter text. Check its width next to the row's text in light and dark mode. (#9)
- [ ] Under the Now line: "Free until 3:30 PM" when nothing runs, "Free from 4 to 5:30 PM" while a block runs. Gaps under 15 minutes are skipped. Timed tasks, habits and calendar events all count as busy. (#9)
- [ ] A timed habit earlier today fades like a past task. (#9)
- [ ] An undated task untouched for a long time: on the first visit of the day it rests, and Today updates straight away. Nothing is deleted. (#6)
- [ ] With several timed blocks earlier today, open the main window on Today: it opens with the Now line about a quarter of the way down and the current block in view, no animation. With only one or two earlier blocks the header (day arrows, Quick capture) stays in view too. Scroll up: the earlier blocks and the header are there. (#28, #30)
- [ ] With no blocks earlier today, or with a first thing card showing, open Today: it opens at the top, the header, first thing and Today's habits in view. (#30)
- [ ] Step to yesterday with the left arrow, then press the right arrow: Today shows and nothing scrolls, the arrows stay under the pointer. Step to yesterday again and press Back to today: it scrolls gently to the Now line. With Reduce Motion on it jumps there instead. Other days open at the top. (#28, #30)
- [ ] With calendar events on (Mac Calendar or Google), Today: "From your calendar" sits below the timeline, events that have ended are gone, all-day ones stay, at most three show and "and N more" opens the rest. Another day lists its ended events too. (#28)
- [ ] A day with no timed tasks but a timed calendar event still to come: "Nothing with a time today. The day is open." does not show. With no timed events, or only ones that have already ended today (so "From your calendar" does not list them), it does. (#28, #30)
- [ ] Set `yapi.lastOpened` three days back (as in section 4) and open Today: the welcome back card shows at most three things, has no pet face of its own, and Today opens at the top with the card in view. None of the card's tasks are listed again under Any time today. Tasks from earlier days sit in a closed "From earlier days" line with no number; open it to see them. List still shows them all. (#28)
- [ ] With the main window open on Today and scrolled down, set `yapi.lastOpened` three days back and open the menu bar: Today scrolls up so the welcome back card is in view. Press Continue: it goes back to the Now line (or stays at the top when nothing is earlier today). (#30)
- [ ] Turn on the first thing, pick a task in the evening, set `yapi.lastOpened` three days back and open Today the next morning: that task shows once, on the first thing card, not on the welcome back card too. (#30)
- [ ] Tick today's first thing on the timeline or as a pebble: the first thing card goes. Press Undo on it under Done today: it comes back as a plain task and the first thing card does not come back. (#30)
- [ ] With the card showing, tick a card task on the card: it leaves the card, a reminder for it does not fire, the pet cheers and the tally goes up by one. Tick a card task on the timeline instead: it leaves the card too. (#28)
- [ ] On that return the sidebar pet says "Oh, you're here. Good to see you." once, not "You did it.". Switch to List and back to Today: no second hello. (#28)
- [ ] A timed task in a folder from your list: no folder chip on its row, the colour bar shows the folder and hovering the bar names it. Remove that folder in Settings: the chip comes back on the row. (#28)
- [ ] A task with a stated length ("write 30 min at 4pm") and a "Guess how long" guess: the row shows "30m" by the time and no "Guessed N min" line. List still shows the guess. (#28)
- [ ] VoiceOver, Today: section titles and the Now line are read as headings; the current block's time left is read once, by its bar. (#28)
- [ ] Set a reminder on an untimed task, tick its pebble under Any time today: the reminder does not fire. Same with Mark done on the focus summary. (#29)

## 6. Focus and timers

- [ ] "10 min on this" on a task with a tiny step: the focus line uses the tiny step as its intent. (#8)
- [ ] Watch the focus line for a minute: the bar drains about every 5 seconds. (#8)
- [ ] Hover the focus line, press +5 min: 5 minutes are added. Press End: "You worked Nm" for a few seconds. (#8)
- [ ] Let a session run out: a quiet "Time's up", no sound, no window. +5 min then counts from now. (#8)
- [ ] Start a session in the Focus view: the menu bar shows the same session, and ending it in one place ends it in both. (#8)
- [ ] Start a 25 minute session, quit normally after about 5 minutes, relaunch 40 or more minutes later: the session shows about 5 minutes. Repeat with Force Quit: it shows 25. (#16)
- [ ] Guess 20 min on a task, start "10 min on this", wait 15 or more minutes, tick the task: the focus line goes and the task records 10 minutes. (#16)
- [ ] Guess 30 min, start and stop a session within seconds, tick about 30 minutes after the guess: it records about 30, not 1. (#16)
- [ ] Tick a task, untick it, work longer, tick again: the second tick records the new time. (#16)
- [ ] Start "10 min on this" on a task, capture "I finished <task>", then press Undo last capture: the task is open again and the focus line is back with its time left. (#21)
- [ ] Do that, then press End: the task's "came back" count and the pet's tally each went up by one in all, not two. (#25)
- [ ] After 3 or more finished tasks of the same kind (same first verb and folder), right-click a new one > Guess how long: "Similar tasks took about N min" with "Use this". Nothing is set until you press it. (#7)
- [ ] With your older finished tasks, the suggestion is sensible, not hours long. (#7)

## 7. Folders

- [ ] Settings > Folders: Inbox is last and cannot be renamed or removed. (#3)
- [ ] Add a folder with a colour, an icon and a few words: it appears in order, and a capture with one of its words lands there. Adding stops at 12 folders, Inbox included. (#3)
- [ ] Type in "Try a note": it shows which folder a sample capture would land in. (#3)
- [ ] Move a folder up or down: the new order shows in the List folder menu. (#3)
- [ ] Rename a folder that has tasks and habits: they all carry over to the new name. (#3)
- [ ] Remove a folder: it asks first, then its tasks and habits move to Inbox. Nothing is deleted. (#3)
- [ ] List folder menu > "Edit folders...": opens Settings. Filter List by a folder, then rename or remove it: the filter resets. (#3)
- [ ] Right-click a task in Today and in List > Move to folder: the current folder is greyed out, the move happens at once and stays. (#18)
- [ ] Capture "buy groceries", change the chip to Relationships, save. Repeat with "groceries for the week". Capture "groceries list": the chip shows Relationships (the on-device model may still pick another default folder). (#18)
- [ ] Capture "groceries for the hackathon": Friends, since the folder's own word wins. (#18)
- [ ] Settings > Folders shows "Yapi has learned N words from your changes", updating while open. "Forget what it learned" resets it and greys out. (#18)
- [ ] Make a folder "Gym", move "treadmill session" there twice, rename it "Fitness": "treadmill" suggests Fitness. Remove it: no suggestion. (#18)
- [ ] Remove Work, add Work again, move a task into it twice from the folder chip, relaunch: the guess still offers Work for those words. (#21)

## 8. Pet

- [ ] Leave Yapi alone for 3 or more hours (or overnight), then open the menu bar, including while the main window is open: the pet curls up briefly, then says hello once for a few seconds. (#10, #19, #21)
- [ ] Finish a hard task or one you came back to: a bigger cheer. An ordinary task: a smaller one. Finishing many tasks does not make it bigger. (#10)
- [ ] Start focus on a task and tick it: its "came back" count goes up by one, the same as End then tick. (#19)
- [ ] The tally line shows under the pet in the sidebar and at the top of Patterns, and only goes up. (#10)
- [ ] The pet's idle line is different on a different day. (#10)
- [ ] The pet is a plain cat symbol, not an emoji, in the sidebar, the menu bar header and the Today card, in light and dark mode. Its mood shows as a small symbol at its top right (sparkles when happy, zzz when napping, a waving hand on hello), and idle shows the cat alone. In the menu bar it is small but readable. (pet symbols PR)

## 9. Calendar and get ready

- [ ] Week view in light and dark mode: event blocks sit well next to task blocks. A long event (9 AM to 6 PM) does not crowd out tasks in the same hour. All-day events are in the any-time row. (#5)
- [ ] Month view: a quiet count of events on each day. (#5)
- [ ] An event across midnight is cut at midnight. An event in both Mac Calendar and Google shows once. Right-clicking an event offers only "Open this day". (#5)
- [ ] An event 23:00 to 00:00 and a one-hour task at 23:30: the grid runs to midnight and both blocks stay inside the column. (#16)
- [ ] Settings with Mac Calendar on: the Get ready toggle shows, and "Get ready time" shows once it is on. No Calendar prompt. With Mac Calendar off, neither shows. (#17)
- [ ] Add an event about 40 minutes ahead with 10 minutes set: "Get ready for <title> in 30m", then "<title> starts in 10m" at the get-ready point, gone once it starts. It refreshes every 30 seconds and never says "0m". (#17)
- [ ] All-day events, tomorrow's events and events more than 2 hours away show no line. (#17)
- [ ] Hover the line: "From your Mac Calendar. Starts at <time>." Grey secondary text, never red. (#17)

## 10. First thing

- [ ] Settings shows "Tomorrow's first thing" with the toggle off. Turning it on shows "Ask from" with 8 PM. (#15)
- [ ] Set "Ask from" to the current hour, open the menu bar with nothing picked: the row sits below the card, folded to "Pick tomorrow's first thing" and "Not now". Click the title: up to three open tasks. (#23)
- [ ] With today's first thing picked and the row up: the First thing line still shows in the card, once, and is not in Any time or Next as well. (#25)
- [ ] "Not now" hides the row for the rest of the evening, also after reopening the menu bar. (#15)
- [ ] Start a focus session in the evening: the row hides, and comes back after End. (#23)
- [ ] Pick one: the row goes. After midnight the menu bar shows "First thing" with "Tiny step: ..." when set, and Today shows the First thing card at the top, with the task not repeated below. (#15)
- [ ] A pick made at 00:30 shows as today's first thing right away. (#15)
- [ ] Tick it in the menu bar, on the card or in the list: it disappears quietly. Leave one undone past midnight: it is gone with no message. (#15)
- [ ] With VoiceOver, use the Tomorrow action on the First thing line: it also clears today's first thing, as the hover Later > Tomorrow does. (#23)
- [ ] Turn the toggle off: the row and the label go. No notification, no window at any point. (#15)

## 11. App cues

- [ ] Settings > When and I'll plans: "Nudge me when I open the app in my plan" is off by default. (#11)
- [ ] Right-click a task > Helpful methods > Plan When / I'll: "When I open Xcode, I'll write one line". Turn the nudge on (Reminders already allowed), switch to Xcode: one quiet notification with the I'll step, no sound, no window. (#11)
- [ ] Switch to Xcode again the same day: nothing. (#11)
- [ ] During your quiet hours: nothing. (#11)
- [ ] A plan "When I launch Chrome" fires for Google Chrome. (#11)
- [ ] Click the notification: Yapi's main window does not open. (#11)
- [ ] Turn the nudge off: no more notifications. (#11)

## 12. Backup

All on test data. Export with Settings > Move to a new Mac > Export backup, import with Import backup.

- [ ] Start a focus session, then import a backup with Replace: no crash, no focus line. (#16)
- [ ] Open the flexible timer sheet and let it run, then import with Replace: no crash, the sheet closes. (#21)
- [ ] Capture something, then import with Replace: "Undo last capture" is gone from the menu bar. (#25)
- [ ] Export with app cues on, turn cues off, import with Replace: cues fire without a relaunch. (#19)
- [ ] Export with ⌃⌥K as the shortcut, Reset it, import with Replace: ⌃⌥K works without a relaunch. (#12)
- [ ] If you have a backup file from before v2, import it with Merge: it imports, and folders keep their names, colours and words. (#3)

## 13. Accessibility

- [ ] VoiceOver, menu bar: the icon reads "Yapi"; menu rows and section doors read their words only. (#14)
- [ ] VoiceOver, a task line in the menu bar: the actions rotor lists "10 min on this" (only while no session runs), Done, "In 15 minutes" and Tomorrow. On a First thing line the tiny step is read with it. (#14, #23)
- [ ] VoiceOver, the focus line: reads "Now, <intent>, N minutes left", actions "+5 min" and "End session"; its bar reads "Time left" and the minutes. (#14, #23)
- [ ] VoiceOver, Focus view: the ring reads "Time left" with minutes and updates; at zero it reads "Time's up, keep going if you like". (#14, #19)
- [ ] VoiceOver, Today: arrows read "Previous day" and "Next day"; the current block says "Happening now", earlier ones "Earlier"; Done buttons read "Done"; the current block's bar reads "Time left in this block", "25 minutes left". (#9, #14, #19)
- [ ] VoiceOver, Calendar: Week items say Habit, Task or Calendar event, plus Done; a day header or month cell opens that day. (#14)
- [ ] Give a habit an "After I ..." anchor. The Habits screen row shows it under the title, and VoiceOver reads it with the habit. (tidy PR)
- [ ] VoiceOver: mood and colour pickers mark the selected option. (#14)
- [ ] Reduce motion on: the pet sits still in Focus and the flexible timer; the capture bar and journal recorder circles do not pulse; the focus ring, the menu bar bar and the timeline bar step without easing. (#9, #14)
- [ ] Return and Escape work in each method sheet (When, tiny step, thought check, guess how long, flexible timer, weekly review); Escape works in the journal recorder and the backup import sheet. (#14)

## 14. Settings

- [ ] On test data: with a focus session running, a pet tally showing and some learned folder words, Settings > Your data > Delete all data: no crash, the focus line and tally are gone, the pet is calm, Folders shows nothing learned. (#16, #18, #19)
- [ ] On test data: end a focus session so its summary shows, then Delete all data: no crash, the summary is gone. (#21)
- [ ] On test data: open the flexible timer sheet and let it run, then Delete all data: no crash, the sheet closes. Wait a minute, then Export everything as JSON: `pomodoroSessions` is empty. (#21, #25)
- [ ] On test data: capture "I finished <task>" while "10 min on this" runs on it, then Delete all data: "Undo last capture" is gone from the menu bar. (#25)
