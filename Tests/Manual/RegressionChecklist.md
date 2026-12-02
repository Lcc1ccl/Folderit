# Folderit MVP Manual Acceptance Record

Scope: current MVP in `docs/PRD.md` and `docs/VERIFICATION_CHECKLIST.md`.

Executed records: [2026-11-28 macOS acceptance](../../docs/verification/2026-11-28-mvp.md). Use the blank form below for another build.

Date: __________
Machine / macOS: __________
Build / commit: __________
Application / version: __________
Dialog type (Open / Save / Choose Directory): __________
Dialog implementation (standard / custom): __________

## Scenario record

Record each applicable scenario separately. Use PASS, FAIL, NOT RUN, UNSUPPORTED, or NOT APPLICABLE; include a reason for the latter three.

| Scenario | Expected result | Status | Evidence / observed path |
|---|---|---|---|
| Finder window available | Automatic navigation without clicking a recommendation | NOT RUN | |
| Multiple Finder windows/tabs | Last focused open directory wins | NOT RUN | |
| Click empty search after automatic navigation | Pinned directories, open Finder directories in focus order, then recent directories | NOT RUN | |
| Pin / unpin any directory result | The row moves immediately, preserving the search and host location; pins survive relaunch | NOT RUN | |
| Open, save, choose or cancel in host | Confirmed directories appear in system recency order; cancellation does not add a place | NOT RUN | |
| More than five open directories | All are available by scrolling; identical paths are deduplicated | NOT RUN | |
| First character typed | Match open-directory names/paths and start global search | NOT RUN | |
| Matching Finder directories | Appear below the fixed pins and above global results; duplicate paths appear once | NOT RUN | |
| Global loading or failure | Matching Finder section remains available | NOT RUN | |
| No Finder match / clear query | Hide empty section / restore open directories and recents | NOT RUN | |
| Finder window closes or changes directory | Update entries without changing query or navigating again | NOT RUN | |
| Manual choice during pending automatic navigation | Late automatic apply cannot overwrite the choice | NOT RUN | |
| Select a result | Collapse results and retain the search entry | NOT RUN | |
| Finder in background | Context remains usable | NOT RUN | |
| Closed Finder source | Closed window/tab is excluded | NOT RUN | |
| Manual navigation after automatic apply | No repeated override | NOT RUN | |
| No Finder process or usable window | Attached search input appears | NOT RUN | |
| Directory search result | Dialog navigates to selected directory | NOT RUN | |
| File search result in Open | Parent directory opens and file is selected | NOT RUN | |
| Directory-only picker | File results are filtered | NOT RUN | |
| Save navigation | Typed filename survives; no final submit | NOT RUN | |
| Same-name search results | Parent paths distinguish results | NOT RUN | |
| Empty / failed / stale query | Clear state; late results do not overwrite current query | NOT RUN | |
| Missing permissions | Clear recovery; no repeated automation attempts | NOT RUN | |
| Dialog move, close, or app switch | Overlay follows or hides; pending apply cancels | NOT RUN | |
| Focus and Escape | Search takes focus only on interaction; host dialog is not cancelled | NOT RUN | |
| Final confirmation | User remains responsible for Open / Save / Choose | NOT RUN | |

## Evidence summary

- Build and targeted automated checks:
- Detection / search / apply timing:
- Runtime screenshots or logs:
- Unsupported or untested cases:
- Failures and follow-up:

A single application pass does not establish cross-application compatibility. Preview and historical tests are not live acceptance evidence.
