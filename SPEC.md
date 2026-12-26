# Focus: product and build spec

A personal Mac app with an always-visible focus widget, a daily tracker, goals and monthly reports.

"Focus" is a working name. Version 1, written 26 December 2026.

## How to use this spec

Instructions for Claude Code:

- Build one phase at a time, in the order in section 11. Stop at the end of each phase and report what passed and what needs checking by hand.
- Write the tests for a phase before its code. Each scenario in section 10 has an ID; use the ID in the test name.
- Scenarios marked **manual** can't be proven by a test. List the exact steps and ask the user to try them. Do not report them as passing.
- If the spec is silent or contradicts itself, ask. Do not add features from section 12.
- Numbers in the mockup are sample data. Where they differ from a rule here, the rule wins.

Mockup: https://claude.ai/artifact/4BGD88Nr1HfFkpGcxEHFvT (private; the user can export the screens as PNG into `design/`).

## 1. Decisions

The user confirmed all six as written on 26 December 2026, along with W1 to W4 for phase 0.

| # | Decision | Why | Cost |
|---|---|---|---|
| D1 | The widget floats over other windows. It does not push them aside. | macOS has no public way for an app to reserve screen space. | It covers about 70 px at the right edge. |
| D2 | The app lives in the menu bar and has no Dock icon. | Needed for the widget to stay above other apps' full-screen windows. | The app doesn't appear in the Dock or Cmd-Tab. |
| D3 | The check-in has an optional one-line note, saved to that goal. | Reports show notes per goal, but the daily note covers the whole day. | One more field in the check-in. |
| D4 | A session pauses when the Mac sleeps. | Time asleep is not focus time. | You resume by hand after waking. |
| D5 | Minimum macOS 15. | Recent SwiftUI, and one version to test. | Won't run on older versions. |
| D6 | All data stays on this Mac. | It's a personal app. | No sync and no phone access. |

## 2. What it does

The user sets goals, plans blocks of time for the day, and starts a session. The widget shows what they should be doing and how long is left. Logging happens by working: sessions fill in the daily tracker, and the tracker fills in the monthly report.

Rules that hold everywhere:

1. The widget is visible whenever the app is running.
2. Only one session can be active at a time.
3. The widget never takes keyboard focus unless the user clicks its text field.
4. Progress is shown as time spent against time planned, never as a guessed percent complete.

## 3. Terms

| Term | Meaning |
|---|---|
| Goal | An outcome with an optional due date and a weekly time plan |
| Milestone | A step within a goal, ticked when reached |
| Planned block | A goal, a title, a day, a start time and a length |
| Session | A stretch of work on one goal. It may come from a planned block. |
| Segment | An unbroken run of the clock inside a session. Pausing ends one, resuming starts another. |
| Check-in | The question asked when a session ends |
| Outcome | `done`, `extended` or `distracted` |

## 4. The widget

### 4.1 Window behaviour

Use an `NSPanel` subclass hosting SwiftUI. Do not use WidgetKit: normal windows cover desktop widgets.

- Style mask: `.borderless`, `.nonactivatingPanel`
- Level: `.screenSaver`. `.floating` and `.statusBar` are reported to sit below full-screen content.
- Collection behaviour: `.canJoinAllSpaces`, `.canJoinAllApplications`, `.fullScreenAuxiliary`, `.stationary`, `.ignoresCycle`
- App activation policy: `.accessory` at all times (`LSUIElement` = true)
- `hidesOnDeactivate = false`, `becomesKeyOnlyIfNeeded = true`, and `canBecomeKey` returns true so the note field can take typing
- Show it with `orderFrontRegardless()`

Reference: https://developer.apple.com/forums/thread/826308. This was tested by its author on macOS 26. Prove it on the user's Mac in phase 0 before building on it.

Position and size:

- 12 px from the right edge of the chosen display's `visibleFrame`, centred vertically by default.
- The window is only as large as what is drawn, so clicks beside it reach the app underneath. When it changes size, the right edge stays still.
- Reposition on `NSApplication.didChangeScreenParametersNotification`. If the chosen display is unplugged, move to the primary display and return when it comes back.

Hover must work while another app is active, so use an `NSTrackingArea` with `.activeAlways`. Open after the pointer rests for 150 ms. Collapse 300 ms after it leaves.

### 4.2 States

| State | Size (px) | Shows | Leaves when |
|---|---|---|---|
| Slim, active | 60 × 400 | Time left as `h:mm`, a column that drains, the session title turned vertically ("Paused" while paused) | Hover or click opens it |
| Slim, idle | 60 × 400 | An empty column and the label "Pick a focus" | Hover or click opens What's next |
| Open | 320 wide | Title, goal, time left as `h:mm:ss`, bar, "2 h session, 48 min spent", the buttons below | Pointer leaves, or the collapse button |
| Check-in | 320 wide | "How did it go?", time spent, note field, three buttons | Only by choosing one of the three |
| What's next | 320 wide | What was just logged, then today's remaining blocks | Starting one, or the pointer leaves |

Under one minute, the slim bar shows seconds (`0:45`) so it never reads `0:00` while running.

Open state buttons: Pause or Resume, Add 15 min, Finish session, and a link to open Today.

What's next lists today's planned blocks that have no session yet, earliest first, including ones whose time has passed. With none left, it offers a goal picker and lengths of 25 min, 1 h and 2 h.

### 4.3 Session lifecycle

```
            start               time up / Finish
  (none) ----------> running ---------------------> checkin ----> ended
                      |  ^                            |
                pause |  | resume                     | Need 15 more minutes
                      v  |                            v
                     paused --- Finish ---> checkin  running
```

- **Time up:** close the segment at the exact moment the time ran out, even if the check-in is answered hours later. The check-in opens by itself without taking focus. No time is counted while it waits.
- **Finish session:** closes the segment now and opens the same check-in.
- **Done as planned:** ends the session. The outcome is `done`, or `extended` if time was ever added.
- **Need 15 more minutes:** adds 15 minutes to whatever is left and starts a new segment now. Keep any note already typed.
- **Got distracted:** ends the session with outcome `distracted`, even if time was added.
- **Add 15 min** counts as added time in the same way.

### 4.4 Keeping time correctly

- Never count ticks. Time spent = the sum of segment lengths, computed from stored timestamps. A timer only redraws the screen.
- Write every change of state to the database before showing it.
- While running, update `last_seen_at` every 30 seconds.
- **Sleep:** on `NSWorkspace.willSleepNotification`, close the segment and pause.
- **Quit:** close the segment and pause. The session is still there on next launch.
- **Crash or power loss:** on launch, if a session is `running` with an open segment, close it at `last_seen_at` and pause. If the time had already run out by then, go to the check-in.

## 5. Main window

Opened from the menu bar item or the widget. Default 1280 × 860, minimum 900 × 640, with a sidebar: Today, Goals, Reports.

The menu bar item offers: Open Focus, Pause or Resume (when a session is active), Settings, Quit.

### 5.1 Today

- Date heading, then "1 h 18 min done of 5 h 30 min planned". Done covers all goals today, including the running session.
- **Timeline** with Planned and Actual columns and a line at the current time. It shows 06:00 to 18:00 and grows to fit anything earlier or later. The Actual column draws segments, so pauses show as gaps.
- **Plan a session:** goal, title, day, start time, length. Blocks on the same day can't overlap. Click a block to edit, delete or start it.
- **Active session card:** goal, time left and bar. Hidden when nothing is active.
- **Daily habits:** a tick list that starts empty each day. Habits can be added, renamed, reordered and archived. Archiving keeps past ticks.
- **Note for today:** saved automatically one second after typing stops, and when the window closes.
- Arrows move to other days. Past days can be read, and their notes and habits edited. Sessions can't be edited in version 1.

### 5.2 Goals

- One card per goal in the user's order. The first is the large card with its milestones; the others are smaller and open to show theirs.
- Each card shows name, outcome and due date, time this week against this week's plan, Start a session, and a link to this month's report.
- **Start a session** asks for a title and length. It is disabled while another session is active, with the reason shown.
- **New goal** and edit: name, outcome, due date (optional), colour, hours per week.
- Changing hours per week applies from the current week on. Earlier weeks keep the plan they had.
- Ticking a milestone stores the time. Unticking clears it.
- Goals are archived, not deleted, so old reports still work.

### 5.3 Reports

One report per goal per month, with tabs for goals and arrows for months. The next arrow stops at the current month.

| Section | Contents |
|---|---|
| Total | Time spent, bar, "of 38 h planned through 27 December", comparison with last month, active days |
| Time each day | One bar per day. Pointing at a bar shows the date and time. |
| Week by week | Time against plan for each week |
| How sessions ended | Counts of each outcome, and which part of the day went best |
| Milestones reached | Those ticked in this month, with dates |
| Notes | The goal's three most recent session notes this month |

Exact rules:

- **Days** are in the Mac's current time zone. A segment that crosses midnight is split between the two days.
- **Weeks** start on Monday and are cut at the month's edges.
- **Weekly plan for a cut week** = weekly plan × days in the month ÷ 7, rounded to the nearest 5 minutes.
- **Planned time for the month** = the sum of those weeks. For the current month, stop at the end of the current week.
- **Plan before the goal existed** is zero.
- **Comparison:** for a finished month, compare whole months. For the current month, compare with the same number of days at the start of last month. If the goal has no time logged last month, say there is nothing to compare yet.
- **Active days** = days with any time logged, out of days so far.
- **Outcomes** count ended sessions by the day they started. An active session adds to the time but not to the counts.
- **Part of the day:** morning is a start before 12:00. Compare the share of `done` outcomes. Show the sentence only when both parts have at least three sessions and the shares differ.
- **Over plan:** the bar stops at full; the text shows the real figures.
- **Chart scale:** the top of the axis is the busiest day rounded up to a whole hour, at least 1 h.

### 5.4 Settings

- Open at login (use `SMAppService`; off by default)
- Which display the widget is on
- Widget height on screen: top, middle or bottom
- Show over full-screen apps (on by default). When off, use level `.floating` and leave out `.fullScreenAuxiliary` and `.canJoinAllApplications`.

## 6. Look

Fonts: Barlow, and Barlow Condensed for large times. Both are under the SIL Open Font License; bundle them with their licence files. Digits must not shift as the timer runs, so give each digit a fixed width if the font has no tabular figures.

| Use | Colour |
|---|---|
| Widget background / border | `#0F1318` / `#4A5563` |
| Widget button / empty column | `#2F3843` / `#2A323C` |
| Widget text / quieter text | `#FFFFFF` / `#B4BFCB` |
| Window background / sidebar | `#FFFFFF` / `#E6EBF0` |
| Text / quieter text | `#1D2630` / `#4C5967` |
| Main button | `#1D2630` with white text |
| Lines | `#DCE2E8` |

Goal colours. The user picks one per goal, and it is used the same way on every screen.

| Name | On dark (widget) | Bars | Card | Bar track |
|---|---|---|---|---|
| Orange | `#FF8A3D` | `#C24E00` | `#FFE9DA` | `#F4C9AC` |
| Purple | `#A996F0` | `#56439C` | `#ECE9F6` | `#CFC8E8` |
| Blue | `#6DB8FF` | `#1F5F9E` | `#E2EDF8` | `#BBD3EA` |

- Corners: 18 px widget, 16 px cards, 10 px buttons. Click targets are at least 44 px high.
- Version 1 has one look: the widget is always dark and the main window always light.
- Follow Reduce Motion: change size without sliding.
- Every control has a VoiceOver label. The chart has a text summary.
- Durations read "1 h 18 min", "2 h", "45 min". Dates and clock times follow the Mac's settings.

## 7. Tech

- Swift 6, SwiftUI with AppKit for the panel, Xcode 16.3 or later
- SQLite through GRDB 7 (https://github.com/groue/GRDB.swift)
- XcodeGen, so the project is defined in `project.yml` and the `.xcodeproj` is generated and not committed
- Swift Testing for tests. No other dependencies.
- Not sandboxed, signed to run locally. This is for one Mac, not the App Store.

```
project.yml
SPEC.md
CLAUDE.md
App/                 SwiftUI views, panel, menu bar, settings
  Widget/  Today/  Goals/  Reports/  Resources/Fonts/
FocusCore/           local Swift package, no UI imports
  Sources/FocusCore/
    Model/           records
    Store/           database, migrations, queries
    Session/         lifecycle and time rules
    Report/          report calculations
  Tests/FocusCoreTests/
```

All rules in 4.3, 4.4 and 5.3 live in `FocusCore`. It takes the clock, calendar and time zone as inputs so tests can set them. Views hold no rules.

Commands:

```bash
brew install xcodegen
xcodegen generate
swift test --package-path FocusCore
xcodebuild -project Focus.xcodeproj -scheme Focus -destination 'platform=macOS' -derivedDataPath build build
open build/Build/Products/Debug/Focus.app
```

## 8. Data

Stored at `~/Library/Application Support/Focus/focus.sqlite`. Debug builds use `focus-dev.sqlite`, so testing never touches real data.

Times are UTC, as Unix seconds. Days are local dates as `YYYY-MM-DD`. Turn foreign keys on.

```sql
CREATE TABLE goal (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  outcome TEXT NOT NULL DEFAULT '',
  due_day TEXT,
  color TEXT NOT NULL CHECK (color IN ('orange','purple','blue')),
  sort_order INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  archived_at INTEGER
);

-- The plan for a week is the latest row on or before that week's Monday.
CREATE TABLE weekly_plan (
  goal_id INTEGER NOT NULL REFERENCES goal(id),
  from_week TEXT NOT NULL,
  minutes INTEGER NOT NULL CHECK (minutes >= 0),
  PRIMARY KEY (goal_id, from_week)
);

CREATE TABLE milestone (
  id INTEGER PRIMARY KEY,
  goal_id INTEGER NOT NULL REFERENCES goal(id),
  title TEXT NOT NULL,
  sort_order INTEGER NOT NULL,
  completed_at INTEGER
);

CREATE TABLE planned_block (
  id INTEGER PRIMARY KEY,
  goal_id INTEGER NOT NULL REFERENCES goal(id),
  title TEXT NOT NULL,
  day TEXT NOT NULL,
  start_minute INTEGER NOT NULL CHECK (start_minute BETWEEN 0 AND 1439),
  minutes INTEGER NOT NULL CHECK (minutes > 0 AND start_minute + minutes <= 1440)
);
CREATE INDEX planned_block_day ON planned_block(day);

CREATE TABLE session (
  id INTEGER PRIMARY KEY,
  goal_id INTEGER NOT NULL REFERENCES goal(id),
  planned_block_id INTEGER REFERENCES planned_block(id) ON DELETE SET NULL,
  title TEXT NOT NULL,
  planned_seconds INTEGER NOT NULL CHECK (planned_seconds > 0),
  added_seconds INTEGER NOT NULL DEFAULT 0 CHECK (added_seconds >= 0),
  status TEXT NOT NULL CHECK (status IN ('running','paused','checkin','ended')),
  outcome TEXT CHECK (outcome IN ('done','extended','distracted')),
  note TEXT NOT NULL DEFAULT '',
  started_at INTEGER NOT NULL,
  ended_at INTEGER,
  last_seen_at INTEGER NOT NULL,
  CHECK ((status = 'ended') = (outcome IS NOT NULL)),
  CHECK ((status = 'ended') = (ended_at IS NOT NULL))
);
-- At most one session that has not ended.
CREATE UNIQUE INDEX one_active_session ON session((ended_at IS NULL)) WHERE ended_at IS NULL;

CREATE TABLE segment (
  id INTEGER PRIMARY KEY,
  session_id INTEGER NOT NULL REFERENCES session(id) ON DELETE CASCADE,
  started_at INTEGER NOT NULL,
  ended_at INTEGER CHECK (ended_at IS NULL OR ended_at >= started_at)
);
CREATE INDEX segment_start ON segment(started_at);
CREATE UNIQUE INDEX one_open_segment ON segment(session_id) WHERE ended_at IS NULL;

CREATE TABLE habit (
  id INTEGER PRIMARY KEY,
  title TEXT NOT NULL,
  sort_order INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  archived_at INTEGER
);

CREATE TABLE habit_check (
  habit_id INTEGER NOT NULL REFERENCES habit(id),
  day TEXT NOT NULL,
  PRIMARY KEY (habit_id, day)
);

CREATE TABLE day_note (
  day TEXT PRIMARY KEY,
  body TEXT NOT NULL
);
```

Use GRDB's `DatabaseMigrator` from the first version. If the database can't be opened, show the error and the file's location. Never replace the file.

Settings go in `UserDefaults`.

## 9. Empty states

| Where | Shows |
|---|---|
| No goals | On Goals: "Add your first goal" and the button. The widget's What's next offers the same. |
| Nothing planned today | An empty timeline and Plan a session |
| No habits | "Add a habit" |
| No time logged in a month | The report's planned time, and "No sessions this month" in place of the charts |

## 10. Acceptance scenarios

### Sessions

- **S1** Given no active session, when I start a 2 h block, then a session is running with 2:00:00 left and one open segment.
- **S2** Given an active session, when anything tries to start another, then it is refused and the first is unchanged.
- **S3** Given a session paused after 30 min for 10 min, when I resume, then time spent is still 30 min.
- **S4** Given a 60 min session whose time ran out, when I answer the check-in 3 h later, then time spent is 60 min.
- **S5** Given time ran out, when I choose Need 15 more minutes and later Done as planned, then the outcome is `extended`.
- **S6** Given time was added, when I choose Got distracted, then the outcome is `distracted`.
- **S7** Given I finish a 2 h session after 48 min and choose Done as planned, then 48 min is logged with outcome `done`.
- **S8** Given I typed a note, when I choose Need 15 more minutes, then the note is still there at the next check-in.

### Interruptions

- **I1** Given a running session, when the Mac sleeps for an hour, then the session is paused on waking and the hour isn't counted.
- **I2** Given a running session last seen at 10:20, when the app is killed and reopened at 11:00, then it is paused with the segment closed at 10:20.
- **I3** Given time had run out by the last-seen time, when the app reopens, then the check-in is showing.
- **I4** Given a session waiting at the check-in, when the app is quit and reopened, then the check-in is still showing.

### Widget

- **W1 manual** The bar stays visible above ordinary windows, on every Space, and over full-screen Safari and a full-screen video.
- **W2 manual** While I type in another app, hovering, opening and the check-in appearing don't interrupt my typing.
- **W3 manual** Clicks beside the bar reach the window underneath.
- **W4 manual** Clicking the note field lets me type in it. Clicking back in my editor returns typing there.
- **W5 manual** Unplugging the widget's display moves it to the primary display, and plugging it back returns it.
- **W6** Given the check-in is showing, when the pointer leaves, then it stays open.
- **W7** Given a block without a session, then What's next lists it. Given a block with a session, then it doesn't.

### Planning and goals

- **P1** Given a block from 09:00 to 11:00, when I add one at 10:30, then it is refused. One at 11:00 is accepted.
- **P2** Given 10 h per week, when I change it to 6 h this week, then last week still shows 10 h.
- **P3** Given a ticked milestone, when I untick it, then it leaves the report.
- **P4** Given an archived goal, then it is gone from Goals and What's next, and its past reports still open.

### Reports

- **R1** Given a segment from 23:30 to 00:30, then each day gets 30 min. The same holds across a month's end.
- **R2** Given December 2026 and 10 h per week, then the week of 1 to 6 December has a plan of 8 h 35 min.
- **R3** Given today is 26 December, then the comparison uses 1 to 26 November.
- **R4** Given a running session, then its time is in the total and it is in no outcome count.
- **R5** Given two morning sessions and nine later ones, then the part-of-day sentence is hidden.
- **R6** Given a goal created mid-month, then weeks before it add no planned time.
- **R7** Given 31 March, then the comparison with February covers all of February and nothing beyond it.

## 11. Build order

| Phase | Build | Done when |
|---|---|---|
| 0. Prove the widget | `project.yml`, menu bar item, and a panel with a fixed bar that opens on hover and has a text field | The user confirms W1 to W4 on their Mac |
| 1. Core | Database, session lifecycle, time rules | S1 to S8 and I1 to I4 pass |
| 2. Working widget | All five states on real sessions | W6 and W7 pass; the user confirms W1 to W5 |
| 3. Goals | Goals, weekly plans, milestones | P2 to P4 pass, apart from the report parts |
| 4. Today | Timeline, planning, habits, note | P1 passes |
| 5. Reports | Calculations first, then the screen | R1 to R7 pass, and all of P3 and P4 |
| 6. Finish | Settings, empty states, VoiceOver, Reduce Motion | The user has used it for a full day |

Phase 0 comes first because the whole app depends on the widget staying on top. If W1 fails, stop and discuss it before going further.

For phase 2, a debug-only menu item adds a sample goal and planned blocks to the development database.

## 12. Not in version 1

Sync, a phone app, accounts, calendar import, repeating blocks, dragging blocks on the timeline, editing past sessions, blocking distracting apps, global keyboard shortcuts, dark mode for the main window, report export, AI features, and any link to the Telegram todo app.
