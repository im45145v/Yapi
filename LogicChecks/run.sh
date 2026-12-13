#!/usr/bin/env bash
# Compiles and runs the framework-free logic (text rules, parse merging,
# usage insights, formatting) with plain swiftc. Works on macOS or Linux.
# Not part of the app target (this folder is outside Yapi/).
set -euo pipefail
cd "$(dirname "$0")/.."
R=Yapi
swiftc -swift-version 5 -o /tmp/yapi-logic-check LogicChecks/main.swift \
  $R/Core/Parsing/TextRules.swift $R/Core/Parsing/TaskSplitter.swift $R/Core/Parsing/SpellingCorrections.swift $R/Core/Parsing/ParseMerger.swift $R/Core/Parsing/TaskParser.swift \
  $R/Core/Models/FolderSeed.swift $R/DesignSystem/Format.swift $R/DesignSystem/Copy.swift \
<<<<<<< HEAD
  $R/Core/Usage/UsageInsightsEngine.swift $R/Core/Usage/CaptureStats.swift $R/Core/Habits/CronSchedule.swift $R/Core/Habits/Recurrence.swift $R/Core/Habits/HabitParser.swift $R/Core/Capture/CaptureDraft.swift $R/Core/Parsing/CaptureCommand.swift $R/Core/Calendar/EventProposal.swift $R/Core/Backup/BackupFormat.swift $R/Core/Methods/MethodsLogic.swift \
  $R/Core/Focus/FocusClock.swift
=======
  $R/Core/Usage/UsageInsightsEngine.swift $R/Core/Usage/CaptureStats.swift $R/Core/Habits/CronSchedule.swift $R/Core/Habits/Recurrence.swift $R/Core/Habits/HabitParser.swift $R/Core/Capture/CaptureDraft.swift $R/Core/Parsing/CaptureCommand.swift $R/Core/Calendar/EventProposal.swift $R/Core/Calendar/CalendarEventLayout.swift $R/Core/Backup/BackupFormat.swift $R/Core/Methods/MethodsLogic.swift
>>>>>>> origin/yapi-v2
TZ=Asia/Kolkata /tmp/yapi-logic-check
