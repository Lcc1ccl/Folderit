# Known Issues / Current Bootstrap Blockers

## 2026-04-10 snapshot

### 1. No repository initialized yet
- `git rev-parse --show-toplevel` fails in `/Users/lcc/OPC/07_FolderSwing`
- consequence: no commit history, no branch workflow, no repo-scoped verification commands

### 2. Source scaffold now exists, but repo bootstrap is still incomplete
- `Package.swift` and `Sources/FolderSwingApp/main.swift` now exist
- `Sources/FolderSwingDomain/` and `Sources/FolderSwingServices/` directories also exist
- `git rev-parse --show-toplevel` still fails, so the workspace still has no git root
- consequence: source placement is no longer blocked, but repo hygiene/commit workflow is still blocked

### 3. Initial scaffold does not build cleanly yet
- `swift build` currently fails in `Sources/FolderSwingServices/Permissions/PermissionManager.swift`
- `swift build` also fails in `Sources/FolderSwingServices/DialogDetection/DialogDetector.swift` and `WindowSnapshotProvider.swift`
- consequence: worker-2 can use the checklist and error evidence, but source fixes belong to the implementation lane rather than docs/support

### 4. Current safe docs/support follow-up
- docs/support can now document scaffold state, known build blockers, and verification order
- source edits should still stay with the source owners

## Resolution trigger

These blockers are resolved once the workspace has:

1. a git root
2. a minimal source/project scaffold that builds or has an agreed owner for each blocking error
3. stable ownership boundaries for the first source files
