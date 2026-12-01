# Dialog Detection Spike

Date: 2026-05-29

## Goal

验证 Folderit 能在服务层识别标准 Open / Save / Choose Directory dialog，并输出可供 overlay 吸附的 `DialogContext`。

## What landed

- `FrontAppMonitor`
  - 监听前台 App 激活变化
  - 切换后进入短周期 focused polling
- `SystemWindowSnapshotProvider`
  - 通过 `CGWindowListCopyWindowInfo` 枚举候选窗口
  - 将 Quartz top-left 坐标转换为 AppKit bottom-left 坐标
- `AXDialogInspector`
  - 使用 AX role / subrole / button title / frame 语义确认标准 dialog 或 sheet
  - 区分 `openPanel` / `savePanel` / `chooseDirectory`
- `DialogDetector`
  - 合并 front-app、window snapshot、AX inspector 结果
  - 对同一 dialog identity 保持 `createdAt` 稳定

## Verified automatically

- `swift build` ✅
- `swift test` ✅
  - button titles can disambiguate save/open panels
  - generic sheet/dialog roles are rejected unless file-dialog action semantics are present
  - plain application windows are rejected
  - window matching prefers dialog-like candidates with near-identical frames
  - snapshot coordinates convert into AppKit space
  - detector keeps `createdAt` stable for the same dialog identity

## Runtime caveat

自动化测试只能验证 contract 与 pure helper 行为。真实 Chrome Open / Save / Choose Directory dialog 的检测、跟随与关闭清理仍需在已授权 Accessibility 的真机环境按 `Tests/Manual/RegressionChecklist.md` 验收。
