# FolderSwing P0 Verification Checklist

This checklist is intended for the later implementation/verification lane.

## Quick handoff for worker-2

Use this checklist only after worker-1 has created the initial repo/project scaffold. Recommended order:

1. confirm the git root and top-level folders exist
2. confirm the contract-freeze types are placed in stable locations
3. verify boundaries before testing behavior
4. capture evidence for anything still blocked by missing scaffold or permissions

## A. Repo bootstrap verification

- [ ] Workspace root is a git repository
- [ ] Project has a stable top-level structure (`App/`, `Domain/`, `Services/`, `UI/`, `docs/`)
- [ ] README states P0-only scope and macOS 14+ target
- [ ] Source files are separated from docs-only files

## B. Contract-freeze verification

- [ ] `DialogContext` exists in a stable domain/model location
- [ ] `PermissionState` exists in a stable domain/model location
- [ ] `OverlayEligibility` exists in a stable domain/model location
- [ ] `PathApplyResult` exists in a stable domain/model location
- [ ] failure/degrade semantics are documented in code comments or adjacent docs
- [ ] status transitions are explicit rather than implicit side effects

## C. Architecture boundary verification

- [ ] Accessibility API usage is isolated behind service/adapter boundaries
- [ ] CGWindow inspection is isolated behind service/adapter boundaries
- [ ] Finder automation / Apple Events usage is isolated behind service/adapter boundaries
- [ ] overlay UI code is not mixed into domain logic
- [ ] path transfer logic is not embedded in app bootstrap/menu code

## D. P0 behavior verification

- [ ] standard Open/Save/Choose dialogs are detected
- [ ] overlay appears without taking focus
- [ ] overlay follows dialog movement/closure
- [ ] recent Finder context loads quickly enough for first interaction
- [ ] favorites and recents render in the expected order
- [ ] selecting an item applies the path to the dialog
- [ ] failures degrade safely without breaking the host app dialog

## E. Permission/degrade verification

- [ ] missing Accessibility permission produces an explicit degraded state
- [ ] missing Finder automation permission produces an explicit degraded state
- [ ] the app remains usable in reduced mode when permissions are absent
- [ ] user-facing fallback/error messaging is specific and actionable

## F. Validation evidence to capture later

- [ ] build command and result
- [ ] typecheck/diagnostic result
- [ ] manual verification across 3-5 common macOS apps
- [ ] notes for any unsupported/custom picker cases
- [ ] measured evidence for detection latency, overlay appearance time, and path apply latency
