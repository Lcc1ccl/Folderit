# FolderSwing

FolderSwing 是一个 macOS 14+ 的 Menu Bar 工具。

当标准 Open / Save / Choose Directory dialog 出现时，它会：

1. 检测目标 dialog
2. 在 dialog 下方显示 non-activating overlay
3. 给出 Finder Context / Favorites / Recents 推荐目录
4. 允许点击推荐项，把目标目录应用到当前 dialog

## 当前版本范围

本仓库当前交付的是 **P0 可运行验收版**：

- ✅ Menu Bar app 可启动
- ✅ 标准 dialog 检测
- ✅ 真实 overlay panel 显示 / 更新 / 隐藏
- ✅ Finder 当前目录读取（需 Finder Automation）
- ✅ Favorites / Recents 持久化
- ✅ 点击 overlay 项执行目录跳转
- ✅ 失败安全降级
- ✅ 权限引导菜单

明确不做：

- 全局搜索
- Finder 主窗口首字符接管
- 自绘 / 非标准 picker 适配
- 复杂设置页
- 云同步 / 团队能力

## 运行方式

### 方式 1：SwiftPM

```bash
swift run FolderSwingApp
```

### 方式 2：Xcode

Xcode 可直接打开 Swift Package：

```bash
open Package.swift
```

然后运行 `FolderSwingApp` executable target。

## 必要权限

### 1. Accessibility

用途：

- 检测标准文件对话框
- 向目标 dialog 注入目录跳转输入

### 2. Finder Automation / Apple Events

用途：

- 读取 Finder 当前浏览目录，作为默认推荐

### 降级行为

- 缺 Accessibility：核心能力不可用，只显示权限引导
- 缺 Finder Automation：overlay 仍可运行，但 Finder 默认推荐不可用，仅使用 Favorites / Recents

## 首次验收建议步骤

1. 启动 FolderSwing
2. 如果弹出权限请求，允许：
   - Accessibility
   - Finder Automation
3. 若未自动生效，点击菜单栏中的：
   - `Refresh Permissions`
   - 或 `Permission Guide`
   - 若只想先验收 overlay 外观，可点击 `Preview Overlay`
4. 打开一个支持 App 的标准文件对话框
5. 验证 overlay 出现并点击推荐目录

## 当前承诺支持的 App

- Safari
- Chrome
- Notes
- TextEdit
- Obsidian

这版优先面向这些 App 的标准 dialog 做验收，不承诺非标准 picker。

## 目录跳转策略

当前实现使用保守 fallback：

1. 向目标 dialog 发送 `⌘⇧G`
2. 输入目标目录路径
3. 连续发送 Return，完成切换/确认

这条链路优先覆盖标准系统 dialog。

## 验收重点

请重点确认：

- overlay 不抢主焦点
- overlay 跟随 dialog 位置变化
- dialog 关闭后 overlay 立即消失
- 点击目录后 dialog 成功切到对应路径
- apply 成功后 Recents 更新
- pin/unpin Favorites 可用

更细的检查项见：

- `Tests/Manual/RegressionChecklist.md`
- `docs/VERIFICATION_CHECKLIST.md`

## 当前限制

- 键盘 Enter / Esc 交互依赖 overlay 至少接收一次交互后更稳定；鼠标点击是当前最稳主路径
- Path apply 目前基于标准 dialog 的 `Go to Folder` fallback，不保证所有第三方自定义文件选择器可用
- Finder Automation 若被系统拒绝，需要用户到系统设置中手动开启

## 运行产物

本版本核心运行链路位于：

- `Sources/FolderSwingApp/App/Boot/AppBootstrap.swift`
- `Sources/FolderSwingServices/Overlay/PanelOverlayController.swift`
- `Sources/FolderSwingServices/PathTransfer/PathTransferService.swift`
- `Sources/FolderSwingServices/DialogDetection/*`
- `Sources/FolderSwingServices/FinderContext/*`

## 验证状态

当前仓库内自动验证：

- `swift build` ✅
- `swift test` ✅

手工验收清单已提供，但本地自动化环境是否已授予 TCC 权限取决于运行机器。

### 预览模式

如果当前机器尚未授予权限，也可以先验证 overlay UI：

```bash
FOLDERSWING_PREVIEW_OVERLAY=1 swift run FolderSwingApp
```

或者直接从菜单栏点击 `Preview Overlay`。
