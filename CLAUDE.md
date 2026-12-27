# Focus

A personal Mac focus app. `SPEC.md` is the source of truth; read the relevant section before changing anything. It is kept on the user's Mac and ignored by git: never commit it. If it is missing, ask for it.

## Commands

```bash
xcodegen generate          # after changing project.yml or adding files
swift test --package-path FocusCore
xcodebuild -project Focus.xcodeproj -scheme Focus -destination 'platform=macOS' -derivedDataPath build build
open build/Build/Products/Debug/Focus.app
scripts/deploy.sh          # test, build Release, install to /Applications; uses the real database
```

The version comes from git (`v*` tag, else commit hash; `-dirty` if uncommitted) and shows in Settings.
Run the deploy only when the user asks: opening the installed app migrates their real `focus.sqlite`.

If a test build says a `TestingMacros` plugin was not found (seen with the Command Line Tools only), add
`-Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing`.

## Guardrails

Scope
- Build one phase at a time in the order of SPEC section 11, and stop at the end of each.
- Do not start a phase until the user has confirmed the previous one's manual checks. If W1 fails, stop.
- Do not add anything listed in SPEC section 12. If the spec is silent or contradicts itself, ask.
- No dependencies beyond GRDB. Ask before adding any.

Honesty
- Write a phase's tests before its code, with the scenario ID in the test name.
- Never report a **manual** scenario as passing. List its steps and ask the user to try it.
- Report failing or skipped tests as they are. Never weaken, skip or delete a test to get a pass.

Data
- Never read, change, move or delete the user's real `focus.sqlite`. Debug builds use `focus-dev.sqlite`; tests use in-memory or temporary databases.
- Never replace a database that won't open. Show the error and its location.
- Once a migration has shipped to the real database, never edit it. Add a new one.
- All data stays on this Mac: no network calls, analytics or crash reporting. Don't log goal names, session titles or notes.

Code
- Rules live in `FocusCore`, which imports no UI. Views hold no rules.
- Never read the clock, calendar or time zone directly in `FocusCore`; take them as inputs.
- Compute time from stored timestamps, never by counting ticks. Save a change of state before showing it.
- The widget must never take keyboard focus unless the user clicks its text field.

Git and secrets
- Commit or push only when asked. Never force-push or discard uncommitted work.
- Never commit secrets, databases, build output or the generated `.xcodeproj`.

`.claude/settings.json` blocks or asks about some of these. It is a safety net, not a substitute for the rules.
