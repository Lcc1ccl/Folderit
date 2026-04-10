# Finder Context / Persistence Spike

Date: 2026-04-10

## Scope

This spike covers the next low-risk P0 slice after the initial scaffold:

- Finder context cache/service
- favorites persistence
- recents persistence
- recommended item merge / de-duplication / ordering
- bootstrap wiring for recommendation refresh status

It does **not** implement:

- real Finder automation reads
- overlay rendering
- path transfer into dialogs
- apply-success recent recording

## What landed

- `FinderContextCache` actor
- `FinderContextService` with de-duplication and newest-first ordering
- `FavoritesStore` JSON persistence
- `RecentsStore` JSON persistence + upsert semantics
- `GetRecommendedItemsUseCase`
- `RecordRecentUseCase`
- bootstrap wiring to refresh/log recommendation counts
- tests for:
  - Finder MRU de-duplication and sorting
  - favorites CRUD ordering
  - recents upsert ordering
  - overlay-item merge / priority de-duplication

## Decisions

1. Use JSON-backed persistence first, not SQLite.
   - Reason: smaller diff, easier verification, reversible.
2. Keep Finder provider behind `FinderContextProviding`.
   - Reason: avoids coupling tests and bootstrap to Apple Events before the actual adapter lands.
3. Merge sources in this priority order:
   - Finder Context
   - Favorites
   - Recents
   - Reason: matches the design doc’s P0 ordering and de-duplication rules.

## Verification

- `swift build` ✅
- `swift test` ✅
  - 12 tests passing across 2 suites

## Remaining gaps

- real Finder automation adapter
- overlay UI consumption of recommended items
- recents update on successful path apply
- real app integration/manual verification across supported apps
