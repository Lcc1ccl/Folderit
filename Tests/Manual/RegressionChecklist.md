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

## Finder 键入搜索验收

在 macOS 14 和当前测试机分别运行。用单独的测试文件夹准备同名的本地和外部文件，并打开两个指向同一目录的标签页。

| 场景 | 预期 |
|---|---|
| 文件区连打 `ab`，再用拼音输入「封面」 | 首键现框，搜索词无重字。候选期的方向键、空格、回车、Esc 交给输入法。 |
| 列表、图标、分栏和画廊中悬停屏外项目 | 项目滚入可视区并高亮。输入焦点及原选择保留，分栏中的文件夹悬停不改变浏览目录。 |
| 悬停并点击外部同名行 | 悬停时保留目录。点击后原活动标签页打开精确父目录并选中目标。 |
| 搜索时切换同路径标签、点击 Finder、撤权或移走文件 | 过期请求失效。对已移走项目报告实际错误。 |
| 未索引目录、网络卷、大目录 | 当前目录能独立返回可访问的直接子项。分别记录本地与网络的首键和预览延迟。 |
| 重命名、Finder 搜索、前往文件夹及系统文件面板 | 原生输入照常工作。按上表复测打开、保存和选择目录面板。 |

可把含有 `File179.txt` 的测试文件夹置于 Finder 前台，运行 `FOLDERIT_LIVE_FINDER_FIXTURE=/absolute/fixture swift test --filter FinderTypeSearchTests.livePreviewAndFirstKey`。这项测试使用辅助功能和 Finder 进程级事件拦截。文件应从滚动区之外开始。

A single application pass does not establish cross-application compatibility. Preview and historical tests are not live acceptance evidence.
