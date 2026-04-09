# FolderSwing P0 Non-Goals

This file exists to prevent scope creep while the repo is being bootstrapped.

## Explicitly out of scope for P0

The design doc excludes the following from the first release:

- P1: global filename search
- P2: Finder main-window first-character takeover search
- team collaboration features
- cloud sync
- complex analytics/instrumentation
- complex settings pages
- Finder Sync Extension as a core implementation path
- compatibility work for non-standard/custom file pickers
- big up-front abstractions before the P0 path works

## Guardrails for implementation reviews

Any proposed change should be rejected from P0 if it:

- adds search infrastructure beyond path recommendation/jump
- adds heavy settings/config systems before the core path works
- couples business/domain logic directly to Accessibility, CGWindow, or Apple Events details
- assumes custom picker support is required before standard Open/Save dialogs are reliable
- adds speculative extension points not required for the first release

## Safe P0 focus

The only valid P0 path is:

1. detect standard file dialogs
2. show a non-activating overlay
3. fetch recent/active Finder path context
4. apply that path into the current dialog
5. support favorites, recents, permission guidance, and basic logging
