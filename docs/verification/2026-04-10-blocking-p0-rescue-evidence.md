# FolderSwing blocking P0 rescue evidence — 2026-04-10

## Scope

This record captures fresh verification evidence gathered in the worker-3 verification lane before shutdown preparation.

## Automated verification

### 1. Build

Command:

```bash
swift build
```

Result: **PASS**

Evidence summary:
- `Build complete! (7.44s)`
- Build succeeded with existing Swift concurrency warnings in `Sources/FolderSwingServices/DialogDetection/FrontAppMonitor.swift` about actor-isolated access inside the workspace-notification closure.
- No build errors were reported.

### 2. Test suite

Command:

```bash
swift test
```

Result: **PASS**

Evidence summary:
- `Build complete! (3.41s)`
- `Test run with 27 tests in 6 suites passed after 0.010 seconds.`
- Suites covered:
  - `ContractFreezeTests`
  - `FinderAutomationAndOverlayStubTests`
  - `RecommendationPipelineTests`
  - `OverlaySessionControllerTests`
  - `OverlayInteractionUseCaseTests`
  - `RuntimeBehaviorTests`

### 3. Diagnostics / typecheck tooling

Command:

```text
mcp__omx_code_intel__lsp_diagnostics_directory(directory=<repo>)
```

Result: **N/A for Swift**

Evidence summary:
- The code-intel backend reported: `tsc skipped: no tsconfig found`
- This workspace is a SwiftPM project, so the authoritative compile/typecheck evidence is the passing `swift build` run above.

### 4. Lint / formatter availability

Commands:

```bash
find . -maxdepth 2 \( -name '.swiftlint.yml' -o -name '.swift-format' -o -name '.swiftformat' \) -print
grep -R "swiftlint\|swift format\|swift-format\|SwiftFormat" -n .
```

Result: **No repo-configured Swift linter/formatter found**

Evidence summary:
- No `.swiftlint.yml`, `.swift-format`, or `.swiftformat` file exists in the repo.
- No project script or docs entry referenced SwiftLint / SwiftFormat.

### 5. Focused runtime suite

Command:

```bash
swift test --filter RuntimeBehaviorTests
```

Result: **PASS**

Evidence summary:
- `Build complete! (0.12s)`
- `Test run with 5 tests in 1 suite passed after 0.001 seconds.`
- This focused suite re-confirmed:
  - overlay frame placement below dialogs when room exists
  - overlay flip/clamp behavior near the screen edge
  - dialog stabilization behavior
  - path-transfer success/failure command flow

## Startup / manual-smoke evidence gathered locally

### Preview-overlay startup smoke

Command:

```bash
FOLDERSWING_PREVIEW_OVERLAY=1 swift run FolderSwingApp
```

Execution note:
- The process was launched under a 5-second smoke window and then intentionally terminated.
- The process remained alive until it was terminated, which is consistent with the menu-bar app entering its run loop successfully.

Observed output:
- `Build of product 'FolderSwingApp' complete! (0.13s)`
- No crash output was emitted during the smoke window.

Result: **PASS (startup smoke only)**

## Manual real-Mac evidence still required before final acceptance

Fresh real-Mac interaction evidence is still required for the blocker rescue itself:

1. Accessibility prompt/settings fallback/Refresh recovery
2. Finder Automation prompt/settings fallback/Refresh recovery
3. icon-only menu bar presentation
4. overlay alignment, clickability, repositioning, and host-dialog focus retention

Use `Tests/Manual/BlockingP0RescueChecklist.md` as the focused rescue checklist and `Tests/Manual/RegressionChecklist.md` as broader inherited baseline context.

## Known issues observed during evidence capture

- `swift build` still emits pre-existing actor-isolation warnings in `FrontAppMonitor.swift`.
- Those warnings did not block compilation or test execution, but they should be tracked separately if the team wants a fully warning-clean rescue branch.

## Final integrated leader-branch verification

After the permission, menu-bar, and overlay slices were integrated on the leader branch, the following verification was rerun against the combined rescue state.

### Integrated build

Command:

```bash
swift build
```

Result: **PASS**

Evidence summary:
- `Build complete! (1.22s)`
- The integrated branch compiled successfully after the blocker-rescue slices landed.

### Integrated focused blocker tests

Commands:

```bash
swift test --filter PermissionContractTests
swift test --filter MenuBarStatusItemPresentationTests
swift test --filter OverlayPanelInteractionPolicyTests
swift test --filter RuntimeBehaviorTests
```

Result: **PASS**

Evidence summary:
- `PermissionContractTests`: 3 tests passed.
- `MenuBarStatusItemPresentationTests`: 1 test passed.
- `OverlayPanelInteractionPolicyTests`: 1 test passed, confirming the default overlay policy keeps host-dialog focus while allowing direct clicks.
- `RuntimeBehaviorTests`: 6 tests passed, covering overlay placement / right-alignment / clamp behavior and path-transfer smoke behavior.

### Integrated full test suite

Command:

```bash
swift test
```

Result: **PASS**

Evidence summary:
- `Build complete! (0.09s)`
- `Test run with 33 tests in 9 suites passed after 0.004 seconds.`
- The integrated branch includes the new permission-contract, menu-bar presentation, and overlay interaction-policy suites in addition to the pre-existing runtime and recommendation coverage.

### Integrated preview-overlay startup smoke

Command:

```bash
FOLDERSWING_PREVIEW_OVERLAY=1 swift run FolderSwingApp
```

Execution note:
- The process was observed for 5 seconds and then intentionally terminated.

Result: **PASS (startup smoke only)**

Evidence summary:
- `Build of product 'FolderSwingApp' complete! (0.10s)`
- The app stayed alive until intentional termination (`SIGTERM`), with no crash output during the smoke window.

