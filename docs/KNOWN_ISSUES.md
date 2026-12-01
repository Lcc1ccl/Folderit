# Known Issues

当前版本的限制与实测范围见[0.3.0 使用体验验收](verification/2026-12-02-product-experience.md)和[标准面板兼容性记录](verification/2026-11-28-mvp.md)。下列条目记录旧版本行为。

## 历史归档 · 2026-04-10 acceptance build

### 1. Path apply still depends on the standard `Go to Folder` fallback

当前目录切换通过：

- `⌘⇧G`
- 输入路径
- Return / Return

这对标准系统 dialog 是当前最保守可用路径，但不保证：

- 所有第三方自绘文件选择器
- 所有 Electron / WebView 内嵌选择器

### 2. Keyboard-first overlay interaction is conservative

overlay 已实现 Up/Down / Enter / Esc 处理，但在真机上最稳的主路径仍是：

- 先看到 overlay
- 直接点击条目

### 3. Finder Automation 受 TCC 状态影响

如果 Finder Automation 被拒绝：

- overlay 仍会运行
- Finder 默认推荐项不可用
- 只能显示 Favorites / Recents

### 4. Chrome-only live MVP still targets standard dialogs only

当前目标验收范围：

- Chrome
- Open
- Save
- Choose Directory

非标准 picker 仍可能检测不到，或 path apply 失败；其他 App 也不在本轮承诺范围。

### 5. Manual acceptance still requires a real Mac with permissions granted

自动化测试已经覆盖：

- contract freeze
- overlay session lifecycle
- Finder parser
- path transfer event plan
- apply / recent / favorite use case

但以下仍必须在真机手工确认：

- TCC 权限弹窗与授权后行为
- overlay 焦点体验
- 真实 dialog 中的目录切换
- 多 App 兼容性
