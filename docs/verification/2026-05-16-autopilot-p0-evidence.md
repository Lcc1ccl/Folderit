# Autopilot P0 evidence — 2026-05-16 UTC

## Scope

Autopilot pass based on the current `docs/` requirements for the Chrome-only live MVP.

This pass completed low-risk implementation gaps found during intake:

- Swift 6 actor-isolation warnings in foreground app monitoring were removed.
- Finder context MRU behavior now filters missing directories, de-duplicates normalized paths, sorts newest-first, and caps at 5 items.
- Runtime logs now include app launch, Finder context refresh success/failure, and overlay shown/hidden transitions.
- Preview-overlay launch now bypasses stable-bundle relaunch so the documented preview command can run smoke-only UI validation.

## Automated verification

### Build

Command:

```bash
swift build
```

Result: **PASS**

Evidence summary:

- `Build complete! (0.18s)`
- No build warnings were emitted in the fresh post-fix run.

### Full test suite

Command:

```bash
swift test
```

Result: **PASS**

Evidence summary:

- `Build complete! (0.17s)`
- `Test run with 53 tests in 12 suites passed after 0.046 seconds.`
- Added/confirmed coverage for Finder MRU filtering/limit and preview relaunch bypass.

### Focused recommendation pipeline

Command:

```bash
swift test --filter RecommendationPipelineTests
```

Result: **PASS**

Evidence summary:

- `Test run with 8 tests in 1 suite passed after 0.006 seconds.`
- Confirms Finder context de-duplication, missing-directory filtering, 5-item cap, source priority, favorites, and recents ordering.

### Focused app runtime / permission flow

Command:

```bash
swift test --filter AppRuntimeIdentityAndPermissionFlowTests
```

Result: **PASS**

Evidence summary:

- `Test run with 8 tests in 1 suite passed after 0.001 seconds.`
- Confirms stable bundle environment handling, preview-overlay bypass, and permission prompt/guidance sequencing.

### Preview overlay startup smoke

The app was started via `swift run` with preview-overlay mode enabled.

Execution note:

- The process was observed for 5 seconds and then intentionally terminated.

Result: **PASS (startup smoke only)**

Evidence summary:

- The executable built in 0.17 seconds.
- `preview_smoke_result=PASS_alive_until_terminated`
- Process termination status was `143`, expected from the intentional SIGTERM after the smoke window.

## Manual live acceptance still required

This automated pass does **not** prove the live MVP by itself. The current `docs/README.md` completion definition still requires real Mac / Chrome evidence for:

1. Chrome Open dialog detection, overlay, verified apply, and Recents update.
2. Chrome Save dialog detection, overlay, verified apply, and Recents update.
3. Chrome Choose Directory dialog detection, overlay, verified apply, and Recents update.
4. Accessibility and Finder Automation permission prompt/recovery behavior.
5. Overlay focus retention, movement tracking, and dismissal when the host dialog closes.

Use `Tests/Manual/RegressionChecklist.md` for the final live acceptance record.
