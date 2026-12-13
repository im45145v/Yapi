# Moving Yapi to a new Mac (backup and restore)

Settings > **Move to a new Mac**.

## Export

**Export backup...** saves one human-readable JSON file, for example
`Yapi-Backup-2026-12-03.yapibackup` (pretty printed, sorted keys, ISO 8601
dates). Top-level fields:

| Field | What |
| --- | --- |
| `schemaVersion` | `1`. Newer files are refused with "Update Yapi first". |
| `app`, `appVersion`, `exportedAt` | Header. Files whose `app` is not `Yapi` are refused. |
| `tasks` | Every task (open, done, resting), with times, durations, folder, flags, and `peopleIDs`. |
| `people` | People found in tasks. |
| `habits` | Every habit with its schedule (`recurrenceJSON`, `cron`), paused state, and check-ins as day keys (`doneDays`, `skippedDays`). |
| `journal` | Journal text and metadata. **Audio files are not inside the file**; only their file names. |
| `focusSessions`, `captures` | Focus history and capture history. |
| `folders` | Folders with colour, icon, keywords, order. |
| `settings` | Plain `yapi.*` settings (on/off, numbers, text). |

Never included: the Composio API key (it lives only in the Keychain), anything
whose key mentions composio, api key, secret, token or password, folder
bookmarks, the unsaved capture draft, Composio account ids, and usage samples
(app-switch history stays on the Mac it was recorded on).

## Import

**Import backup...** reads the file and shows the counts first (tasks, habits,
check-ins, journal entries, folders, settings) and what a merge would do.

- **Merge** (default): adds tasks, habits, journal entries, people, focus and
  capture history whose ids are not on this Mac yet. Items already here are
  kept as they are; a habit on both Macs gets the union of its check-in days.
  Folders are matched by name. This Mac's settings are kept.
- **Replace**: first saves a full backup of what is on this Mac now to
  `~/Library/Containers/com.yapi.Yapi/Data/Library/Application Support/Yapi/Backups/Before-Import-<date-time>.yapibackup`,
  then removes Yapi's data here and restores the backup, including its settings.

Reminders are re-scheduled for restored open tasks with reminders on, and
habit reminders are refreshed.

## Daily backup to a folder (optional, off by default)

"Save a backup every day to a folder" asks for a folder (for example one in
iCloud Drive), keeps access to it with a security-scoped bookmark
(`com.apple.security.files.bookmarks.app-scope`), and writes at most one file a
day (`Yapi-Backup-YYYY-MM-DD.yapibackup`, a same-day run overwrites that day's
file). It runs inside Yapi on launch and hourly while Yapi is running: no
launchd job, no background agent. Yapi never deletes older backup files.

## Code

- `Yapi/Core/Backup/BackupFormat.swift`: the file format (pure Foundation),
  settings filter, counts, merge plan. Round-trip checks in `LogicChecks`.
- `Yapi/Core/Backup/BackupService.swift`: SwiftData export/import, safety copy,
  auto export.
- `Yapi/Features/Settings/SettingsView.swift`: `BackupSettingsSection`,
  `BackupImportSheet`.

Not yet clicked through by hand: the save/open panels, Replace on a real
second Mac, and the folder picker for daily backups. The export and merge
preview were checked against the real store on 3 Dec 2026 (4 tasks, 5 folders,
5 people, 2 settings; merge into the same store: 0 new, 4 skipped; no secrets
in the file).
