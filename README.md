# WeekBlocks

A macOS app for **weekly time-blocking with a forced concreteness check**.
Lock in your non-negotiable routines (sleep, meals, exercise), see how
much free time you actually have, then commit blocks of it to plans that
must pass a "is this concrete enough to evaluate?" gate before they're
allowed to save.

## Stack
- macOS 14+ (Sonoma+)
- SwiftUI + SwiftData
- No external dependencies

## Setting up the Xcode project

The `.xcodeproj` isn't included — generate one fresh and drop these files
in. Takes ~2 minutes.

1. Open **Xcode → File → New → Project → macOS → App**.
2. Settings:
   - Product Name: **WeekBlocks**
   - Interface: **SwiftUI**
   - Storage: **SwiftData**
   - Language: **Swift**
3. In *Build Settings*, set **Minimum Deployments → macOS 14.0**.
4. Delete the auto-generated `WeekBlocksApp.swift`, `ContentView.swift`,
   and `Item.swift`.
5. Drag every `.swift` file from this folder into the Xcode project
   navigator. Check **"Copy items if needed"**, target = WeekBlocks.
6. Build & run (⌘R).

On first launch the app seeds three default routines (sleep, meals,
exercise) so the dashboard isn't empty. Delete them anytime.

## File map

```
WeekBlocksApp.swift       @main + ModelContainer
Models.swift              DayOfWeek, TimeBand, RoutineKind, ReviewStatus + helpers
Routine.swift             @Model — fixed or quota scheduling
PlanBlock.swift           @Model — a planned time block, optionally reviewed
ConcretenessChecker.swift Validation rules (title, success criteria, deliverable)
ContentView.swift         Root layout, metrics, week navigation, sheet routing
RoutinesView.swift        Routine row + Routine editor sheet
WeekGridView.swift        DayColumn + BlockChip
BlockEditorView.swift     Add/edit block sheet with concreteness check
ReflectionView.swift      Weekly retrospective sheet
```

## Concreteness rules

A block is allowed to save only when **all three** pass:

| Field | Rule |
|---|---|
| 활동 (title) | ≥ 3 characters |
| 성공 기준 (success criteria) | ≥ 10 characters AND no vague tokens |
| 산출물 (deliverable) | ≥ 5 characters |

Vague tokens currently blocked: `열심히`, `노력`, `대충`, `적당히`, `조금`,
`많이`, `그냥`, `어느 정도`, and standalone `잘` (followed by space or end).

The rules live in one file (`ConcretenessChecker.swift`) so they're easy
to upgrade. Three planned levels:

1. **Heuristic** — current (string length + denylist)
2. **Pattern** — add regex for measurable patterns (numbers, "...개 완성",
   "...정리한다", etc.)
3. **LLM** — Claude API judge ("is this success criterion verifiable in
   under 2 minutes?")

## Data model

```
Routine
├── kind: .fixed | .quota
├── (fixed) dayMask, startHour, durationHours
├── (quota) weeklyHours
└── totalWeeklyHours, scheduleDescription

PlanBlock
├── day, timeBand, durationHours
├── title, successCriteria, deliverable
├── weekStartDate (Monday ISO 8601)
├── concreteVerified (was the check passed at save time?)
└── reviewStatus, reviewNote, reviewedAt (optional)
```

Week start = Monday, calculated via ISO 8601 calendar so it survives
locale changes.

## What's intentionally missing (yet)

- **Hourly time grid** — current week view is day-columns with band-level
  precision (아침/오후/저녁/심야). A pixel-mapped hourly grid is the
  obvious next step but adds enough UI complexity that I left it for v2.
- **Drag-to-move blocks across days**
- **Recurring planned blocks** — only routines recur; planned blocks are
  per-week
- **iCloud sync** — `ModelConfiguration` is local. Flip to
  `.automatic` CloudKit when ready.
- **Notifications** — no reminders fire for upcoming blocks.
- **Menu bar widget** — would be a great companion: "next block in 23
  minutes: Combine 정리 노트 1장 + 동작 예제 1개"

## Keyboard shortcuts

- ⌘K — run concreteness check (in block editor)
- ⌘Return — save (when valid)
- Escape — cancel sheet
