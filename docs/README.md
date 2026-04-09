# FolderSwing Workspace Bootstrap Notes

## Current workspace state

Checked on 2026-04-10 (Asia/Shanghai):

- `/Users/lcc/OPC/07_FolderSwing` is **not** a git repository.
- The workspace contains `.omx/` runtime state, the source design document `folder_swing_技术设计文档（codex交付版）.md`, and an initial SwiftPM scaffold (`Package.swift`, `Sources/FolderSwingApp`, `Sources/FolderSwingDomain`, `Sources/FolderSwingServices`).
- The initial scaffold exists, but `swift build` does not pass yet, so source implementation and verification work should use the documented checklist plus current build-error evidence.

## Purpose of this docs lane

This lane is intentionally limited to documentation and support artifacts so it does not overlap with source scaffolding work.

This docs lane provides:

1. repo bootstrap guidance
2. explicit P0 non-goals
3. a verification checklist for later implementation/validation lanes
4. a known-issues snapshot for current blockers

## Recommended repo bootstrap order

1. Initialize a git repository at the workspace root.
2. Create the top-level project structure described in the design doc:
   - `App/`
   - `Domain/`
   - `Services/`
   - `UI/`
   - `docs/`
   - optional `Tests/`
3. Add the first README that states:
   - P0-only scope
   - macOS 14+ target
   - Menu Bar app + non-activating overlay architecture
   - Accessibility + Finder Automation permissions dependency
4. Add source scaffolding only after the contract-freeze types are agreed and placed in stable paths.
5. Keep system-coupled APIs in service/adapter files instead of app/domain files.

## Initial file-boundary guidance

To reduce merge conflict risk during early parallel work:

- **Docs/support lane**: only `docs/**` and README-style files
- **Source scaffolding lane**: project tree creation, package/xcode scaffolding, empty source shells
- **Implementation lanes**: only after scaffolding and contract-freeze placement are stable

## Required references before implementation

- `folder_swing_技术设计文档（codex交付版）.md`
- `docs/P0_NON_GOALS.md`
- `docs/VERIFICATION_CHECKLIST.md`
- `docs/KNOWN_ISSUES.md`

## Immediate next steps once source work begins

1. Freeze the core P0 contract types in stable source files.
2. Bootstrap a minimal buildable macOS app shell.
3. Add permission, detection, overlay, finder-context, and transfer boundaries without implementing P1/P2 behavior.
4. Run a first end-to-end verification pass only after a buildable repo exists.


## Worker handoff order

- worker-1: create repo/project scaffolding
- worker-2: use `docs/VERIFICATION_CHECKLIST.md` after scaffold exists
- worker-3: maintain docs/support artifacts until source tree is real
