---
name: swiftdata-safety
description: Rules for SwiftData code in Yapi that CI cannot check. Read before adding or changing a @Model, a predicate, a query, an undo, or anything that deletes data.
---

# SwiftData safety in Yapi

CI compiles the app and runs LogicChecks, but never opens a real store. These
rules come from bugs found in review on 13 Dec 2026.

## Models and migration

- Every new stored property is optional or has a default at the declaration,
  so lightweight migration works. Never rename a stored property without
  `@Attribute(originalName:)`, never change its type, never add `.unique` to
  existing data.
- Every `@Model` is listed in `ModelStore.schema`
  (`Yapi/Core/Persistence/ModelStore.swift`).
- Opening the store never deletes, moves or resets it. On failure the app shows
  `StoreProblemAlert` and touches nothing else. Do not add an in-memory
  fallback.
- Owner rule: never delete his tasks. Only an explicit Delete all or a Backup
  Replace (which saves a safety copy first) may remove data.

## Predicates and queries

- Compare stored properties with plain captured values only (Bool, Int,
  UUID, Date, String). Capture values into local `let`s before the predicate.
- No computed properties, custom functions, string methods, `.count` on
  relationships, force unwraps or enum cases inside a predicate. Fetch with a
  simpler predicate and filter the rest in Swift.
- Sort on stored properties.

## Held references

- Anything that keeps a model past the current call (undo closures in
  `CaptureActions` and `RecentCapture`, `@State` in sheets, singletons such as
  `AppState.activeFocusSession`) checks `isDeleted || modelContext == nil`
  before use, and is cleared on wipes.
- Before Delete all or Backup Replace, call `FocusSessions.releaseActive()`.
  It clears the running session, `RecentCapture`, the resumed-session list and
  posts `.yapiSessionsWillBeDeleted` so open views drop their models.
- A model inserted but not yet saved in one context is invisible to a delete
  in another context. Delete or save it in its own context first.

## Counters that only go up

- The pet tally (`CompanionStore`) never goes down by itself. Any path that
  credits a return or a done task (End, tick while focusing, Undo then End)
  must credit it once. Delete all is the only reset.

## Settings in UserDefaults

- `@AppStorage` with a dotted key (`yapi.x.y`) does not refresh when the
  value is written elsewhere with `defaults.set`. Post a notification and
  hold the value in `@State`, as the menu bar does for the capture shortcut.
- Backup Replace rewrites every `yapi.*` key. Anything that starts or stops on
  a setting (hotkey, `CueWatcher`) must resync after `BackupService.apply`.
