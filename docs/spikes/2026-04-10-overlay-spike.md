# Overlay Spike

Date: 2026-04-10

## Goal

把当前 overlay 从 no-op stub 升级为真机可显示、可更新、可隐藏的真实 panel。

## What landed

- `OverlayLayoutEngine`
- `PanelOverlayController`
  - `NSPanel`
  - non-activating panel style
  - SwiftUI-hosted overlay content
  - list rows
  - pin/unpin entry point
  - transient status message
  - Up/Down / Enter / Esc handling
- `OverlaySessionController.hideOverlay()`
- `AppBootstrap` runtime hookup

## Result

当前版本已经不是纯 stub：

- dialog 检测后会进入真实 overlay show/update/hide 链路
- overlay 会根据 dialog frame 重新布局
- item click 可触发真实动作回调

## Local smoke evidence

在当前本机环境中，使用预览模式启动后，`CGWindowListCopyWindowInfo` 能观测到 FolderSwing 的 overlay panel：

- owner: `FolderSwingApp`
- bounds: `360 x 230`
- onscreen: `true`

说明真实 panel 窗口已经被创建并显示。

## Notes

- 当前最稳主路径仍是鼠标点击条目
- 键盘交互已接入，但真实体验仍需手工验收
