#!/usr/bin/env bash
# Compiles and runs the framework-free logic (text rules, parse merging,
# usage insights, formatting, return after a gap) with plain swiftc. Works on macOS or Linux.
# Not part of the app target (this folder is outside Yapi/).
set -euo pipefail
cd "$(dirname "$0")/.."
R=Yapi
# The capture parser needs NaturalLanguage, which only macOS has. Linux
# compiles exactly the same files as before; main.swift guards its checks
# with #if canImport(NaturalLanguage).
EXTRA=""
if [ "$(uname)" = Darwin ]; then EXTRA="$R/Core/Parsing/RuleBasedParser.swift"; fi
swiftc -swift-version 5 -o /tmp/yapi-logic-check LogicChecks/main.swift $EXTRA \
  $R/Core/Parsing/TextRules.swift $R/Core/Parsing/TaskSplitter.swift $R/Core/Parsing/SpellingCorrections.swift $R/Core/Parsing/ParseMerger.swift $R/Core/Parsing/TaskParser.swift \
  $R/Core/Models/FolderSeed.swift $R/Core/Folders/FolderLibrary.swift $R/DesignSystem/Format.swift $R/DesignSystem/Copy.swift $R/Core/Usage/UsageInsightsEngine.swift $R/Core/Usage/CaptureStats.swift $R/Core/Habits/CronSchedule.swift $R/Core/Habits/Recurrence.swift $R/Core/Habits/HabitParser.swift $R/Core/Capture/CaptureDraft.swift $R/Core/Parsing/CaptureCommand.swift $R/Core/Calendar/EventProposal.swift $R/Core/Backup/BackupFormat.swift $R/Core/Methods/MethodsLogic.swift $R/Core/Calendar/CalendarEventLayout.swift $R/Core/Ranking/ReturnLogic.swift $R/Core/Methods/DurationLearning.swift $R/Core/Focus/FocusClock.swift $R/Core/Timeline/TimelineMath.swift $R/Core/Companion/CompanionLogic.swift $R/Core/Methods/CueMatcher.swift $R/Core/Shortcuts/HotkeyShortcut.swift $R/Core/Folders/FolderLearning.swift $R/Core/Ranking/FirstThingLogic.swift $R/Core/Calendar/GetReadyLogic.swift $R/Core/Ranking/MenuBarVisit.swift $R/Core/Persistence/StoreFailureLogic.swift $R/Core/Ranking/MenuBarLines.swift $R/Core/Focus/ReturnCredit.swift $R/Core/Timeline/TodayLogic.swift
TZ=Asia/Kolkata /tmp/yapi-logic-check
