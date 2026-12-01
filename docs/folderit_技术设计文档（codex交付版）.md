# Folderit 技术设计文档（Codex交付版）

> **历史技术参考，非当前开工指令（2026-10-08）。** 当前范围与交互以 [PRD.md](PRD.md) 为准。本文旧版的 Chrome-only、点击推荐、P0 收藏/最近目录、全局搜索后置及相关阶段/验收要求均已失效。保留正文仅供理解现有代码与系统适配方案，不能据此继续旧版范围开发。

## 1. 文档目的

这不是 PRD，也不是方案讨论稿。

这是交付给 Codex 直接开工的**技术实现文档**。目标是让 Codex 在不反复追问的前提下，按 Folderit 首版可落地路径负责。

---

## 2. 首版范围结论

## 2.1 当前只做 P0

### 本期必须实现
- 检测标准 Open / Save / Choose Directory dialog
- 在 dialog 下方显示 non-activating overlay
- 读取最近激活的 Finder 浏览目录
- 将该目录应用到当前 dialog
- 支持 Favorites / Recents
- 支持最小权限引导、错误提示、基础日志

### 本期明确不做
- P1：全局文件名搜索
- P2：Finder 主窗口首字符接管搜索
- 团队能力
- 云同步
- 复杂埋点系统
- 复杂设置页
- Finder Sync Extension
- 非标准自绘文件选择器兼容

## 2.2 首版一句话定义

> Folderit 首版是一个在任意 App 的标准文件选择对话框出现时，自动提供“最近 Finder 路径直达”的 macOS Menu Bar 工具。

---

## 3. 技术前提与硬约束

## 3.1 技术前提
- 系统 Open / Save dialog 不做内嵌控件，采用**外部吸附式 overlay**
- 产品形态是 **Menu Bar Agent + non-activating overlay window**
- 跨应用窗口检测和交互基于 **Accessibility API**
- Finder 当前目录读取基于 **Apple Events / Finder automation**
- 全局搜索暂不进入首版
- 首版仅支持 **macOS 14+**

## 3.2 硬约束
1. 不允许引入 Electron / Tauri / Flutter
2. 不允许使用 Finder Sync 作为核心实现路线
3. 不允许先做大而全的抽象再开发
4. 不允许将 P1/P2 混入首版交付目标
5. 所有与系统 API 耦合的代码必须放入 adapter/service 层
6. 所有跨应用行为必须可失败、可回退、可关闭

---

## 4. 成功标准

## 4.1 P0 技术成功标准

当前仓库交付线以 `docs/README.md` 声明的 **Chrome-only live MVP** 为准：先只承诺 Chrome 标准 Open / Save / Choose Directory dialog 的真机验收；原始 3–5 个主流 App 目标保留为后续扩展验收，不作为本轮完成条件。

- 在 Chrome 中，能识别标准 Open / Save / Choose Directory dialog
- overlay 能稳定吸附、随窗口移动更新、关闭时消失
- 默认推荐最近激活的 Finder 浏览目录
- 用户点击推荐项后，能将当前 dialog 切到该目录；键盘 Enter 作为保守增强路径
- Favorites / Recents 可用

## 4.2 性能标准
- dialog 检测到 overlay 出现 < 300ms
- 推荐路径加载 < 100ms
- 路径应用完成 < 500ms
- 空闲 CPU 占用接近 0
- 常驻内存目标 < 100MB

## 4.3 稳定性标准
- 任意失败都不得影响原 App dialog 正常使用
- 权限未开时，App 进入明确降级模式
- overlay 不得抢走目标 dialog 的焦点

---

## 5. 技术架构总览

```mermaid
flowchart TB
A[Folderit Menu Bar App] --> B[Permission Manager]
A --> C[Dialog Detector]
A --> D[Overlay Controller]
A --> E[Finder Context Service]
A --> F[Path Transfer Service]
A --> G[Persistence]
A --> H[Logger]
A --> I[Settings Store]

C --> C1[Front App Monitor]
C --> C2[CGWindow Snapshot]
C --> C3[AX Dialog Inspector]

D --> D1[Overlay Panel]
D --> D2[Layout Engine]
D --> D3[Input Routing]

E --> E1[Finder Automation Adapter]
E --> E2[Finder MRU Cache]

F --> F1[Dialog Path Apply Adapter]
F --> F2[Fallback Strategy]

G --> G1[SQLite or JSON Repo]
G --> G2[Favorites]
G --> G3[Recents]
```

---

## 6. 模块边界

## 6.1 App Layer
职责：
- 启动应用
- 管理菜单栏图标和菜单
- 初始化核心服务
- 协调权限状态与设置页

不得承担：
- 具体系统 API 细节
- 路径跳转逻辑
- AX 解析逻辑

## 6.2 Domain Layer
职责：
- 数据模型
- 协议定义
- UseCase
- 错误类型
- 排序规则（本期仅 context/favorites/recents）

不得承担：
- AppKit UI 代码
- CGWindow / AX / Apple Events 实现细节

## 6.3 Infra / Service Layer
职责：
- 系统 API 封装
- Finder 路径获取
- dialog 检测
- dialog 路径切换
- 本地持久化

要求：
- 每个 adapter 都有独立协议
- 每个 adapter 都有失败路径与日志输出

## 6.4 UI Layer
职责：
- overlay 面板
- 列表渲染
- 键盘交互
- 错误提示
- 设置页 / onboarding

---

## 7. 推荐工程目录

```text
Folderit/
  App/
    FolderitApp.swift
    AppDelegate.swift
    MenuBar/
      MenuBarController.swift
      StatusItemController.swift
    Boot/
      AppBootstrap.swift

  Domain/
    Models/
      DialogContext.swift
      FinderContextItem.swift
      FavoriteItem.swift
      RecentItem.swift
      OverlaySection.swift
      FolderitError.swift
    Protocols/
      PermissionManaging.swift
      DialogDetecting.swift
      OverlayControlling.swift
      FinderContextServing.swift
      PathTransferServing.swift
      FavoritesRepository.swift
      RecentsRepository.swift
    UseCases/
      GetRecommendedItemsUseCase.swift
      ApplySelectedPathUseCase.swift
      RecordRecentUseCase.swift

  Services/
    Permissions/
      PermissionManager.swift
    DialogDetection/
      DialogDetector.swift
      FrontAppMonitor.swift
      WindowSnapshotProvider.swift
      AXDialogInspector.swift
    Overlay/
      OverlayController.swift
      OverlayLayoutEngine.swift
      OverlayStateStore.swift
    FinderContext/
      FinderContextService.swift
      FinderAutomationAdapter.swift
      FinderContextCache.swift
    PathTransfer/
      PathTransferService.swift
      DialogPathApplyAdapter.swift
    Persistence/
      FavoritesStore.swift
      RecentsStore.swift
      SettingsStore.swift
    Logging/
      Log.swift

  UI/
    Overlay/
      OverlayPanel.swift
      OverlayRootView.swift
      RecommendedListView.swift
      EmptyStateView.swift
      ErrorToastView.swift
    Settings/
      SettingsView.swift
    Onboarding/
      PermissionGuideView.swift

  Tests/
    Unit/
    Integration/
    Manual/
      RegressionChecklist.md

  Docs/
    decisions/
    spikes/
```

---

## 8. 核心数据模型

## 8.1 DialogContext
```swift
struct DialogContext: Equatable, Identifiable {
    let id: String
    let ownerPID: pid_t
    let windowID: CGWindowID
    let frame: CGRect
    let kind: DialogKind
    let appBundleID: String
    let createdAt: Date
}

enum DialogKind: String {
    case openPanel
    case savePanel
    case chooseDirectory
    case unknown
}
```

## 8.2 FinderContextItem
```swift
struct FinderContextItem: Codable, Equatable, Identifiable {
    let id: UUID
    let title: String
    let path: String
    let activatedAt: Date
    let sourceWindowKey: String?
}
```

## 8.3 FavoriteItem
```swift
struct FavoriteItem: Codable, Equatable, Identifiable {
    let id: UUID
    var aliasName: String
    var path: String
    var bookmarkData: Data?
    var orderIndex: Int
    let createdAt: Date
    var updatedAt: Date
}
```

## 8.4 RecentItem
```swift
struct RecentItem: Codable, Equatable, Identifiable {
    let id: UUID
    var path: String
    var title: String
    var lastUsedAt: Date
    var useCount: Int
    var sourceType: RecentSourceType
}

enum RecentSourceType: String, Codable {
    case finderContext
    case favorite
    case manual
}
```

## 8.5 OverlayItem
```swift
struct OverlayItem: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let path: String
    let kind: OverlayItemKind
    let isDefault: Bool
}

enum OverlayItemKind {
    case finderContext
    case favorite
    case recent
}
```

---

## 9. 核心协议

## 9.1 PermissionManaging
```swift
protocol PermissionManaging {
    func refreshStatus() async -> PermissionStatus
    func requestAccessibilityPrompt()
    func canUseAutomation() -> Bool
}
```

## 9.2 DialogDetecting
```swift
protocol DialogDetecting {
    var onDialogChanged: ((DialogContext?) -> Void)? { get set }
    func start()
    func stop()
}
```

## 9.3 OverlayControlling
```swift
protocol OverlayControlling {
    func show(dialog: DialogContext, items: [OverlayItem])
    func update(dialog: DialogContext, items: [OverlayItem])
    func hide()
}
```

## 9.4 FinderContextServing
```swift
protocol FinderContextServing {
    func refreshCurrentContext() async -> [FinderContextItem]
    func latestContext() async -> FinderContextItem?
}
```

## 9.5 PathTransferServing
```swift
protocol PathTransferServing {
    func applyDirectory(_ url: URL, to dialog: DialogContext) async throws
}
```

## 9.6 Repositories
```swift
protocol FavoritesRepository {
    func fetchAll() async -> [FavoriteItem]
    func save(_ item: FavoriteItem) async throws
    func remove(id: UUID) async throws
}

protocol RecentsRepository {
    func fetchAll(limit: Int) async -> [RecentItem]
    func upsert(path: String, title: String, sourceType: RecentSourceType) async throws
    func clear() async throws
}
```

---

## 10. 事件流

## 10.1 启动流
```mermaid
sequenceDiagram
    participant App as App
    participant PM as PermissionManager
    participant DD as DialogDetector
    participant FCS as FinderContextService
    participant OC as OverlayController

    App->>PM: refreshStatus()
    PM-->>App: permission status
    App->>DD: start()
    DD-->>App: onDialogChanged(dialog?)
    App->>FCS: refreshCurrentContext()
    App->>OC: show/update/hide
```

## 10.2 Open/Save 触发流
```mermaid
sequenceDiagram
    participant D as DialogDetector
    participant A as AppCoordinator
    participant F as FinderContextService
    participant R as Repositories
    participant O as OverlayController

    D->>A: dialog detected
    A->>F: refreshCurrentContext()
    A->>R: favorites + recents
    A->>A: merge & sort items
    A->>O: show(dialog, items)
```

## 10.3 用户执行跳转流
```mermaid
sequenceDiagram
    participant O as Overlay
    participant U as UseCase
    participant P as PathTransferService
    participant R as RecentsRepository

    O->>U: selected item
    U->>P: applyDirectory(url, dialog)
    P-->>U: success/failure
    U->>R: upsert recent
    U->>O: hide or show error toast
```

---

## 11. Dialog 检测设计

## 11.1 实现策略
Dialog 检测采用三层组合：

1. **前台应用变化监听**
   - 监听 `NSWorkspace.didActivateApplicationNotification`
   - 只在前台应用变化后短时间内提高检测频率

2. **窗口快照枚举**
   - 使用 `CGWindowListCopyWindowInfo`
   - 找到最可能的候选窗口：owner PID、layer、bounds、name、onscreen 状态

3. **Accessibility 校验**
   - 用 `AXUIElementCreateApplication(pid)` 获取 AX 树
   - 识别是否存在 sheet / dialog / open-save 相关节点
   - 获取目标窗口 frame

## 11.2 检测节奏
- 默认 idle 轮询：500ms
- 前台应用刚切换后：100ms，持续 2 秒
- dialog 出现后：只监听目标窗口 frame 是否变化
- dialog 消失后：回到 idle 模式

## 11.3 判定规则
候选窗口满足以下大多数条件才视为有效 dialog：
- 与前台 app PID 一致
- 窗口 onscreen
- layer 合理
- 尺寸符合普通 open/save panel 特征
- AX 树存在 dialog/sheet 特征节点

## 11.4 非目标
- 不做网页 `<input type=file>` 特判
- 不做自绘 Electron 文件选择器兼容
- 不做所有第三方 UI toolkit 适配

---

## 12. Overlay 设计

## 12.1 窗口类型
- 使用 `NSPanel`
- `nonactivatingPanel`
- `floating` level，但不能遮挡系统主要按钮
- 不参与普通窗口切换

## 12.2 定位策略
优先定位到目标 dialog 下方外侧：
- X：与 dialog 左边对齐，必要时右对齐
- Y：dialog.minY - overlayHeight - 8
- 若底部空间不足：翻到上方
- 若横向越界：自动裁切到可见屏幕内

## 12.3 UI 结构
- 标题行：`Folderit`
- 默认推荐区：最近 Finder 路径
- 分组：Favorites / Recents
- 列表项：图标、title、subtitle、pin 状态
- 底部轻量提示：Enter、Esc、Pin

## 12.4 键盘交互
- Up/Down：切换选中项
- Enter：应用路径
- Esc：关闭 overlay
- Cmd+1：跳 Favorites 首项
- Cmd+2：跳 Recents 首项
- Cmd+F：聚焦内部搜索框（首版可不实现搜索，仅保留空行为或隐藏）

## 12.5 焦点规则
- overlay 不能抢主焦点
- 允许局部接收键盘事件 via local monitor / coordinator 路由
- 若实现复杂，首版允许点击 overlay 后才进入交互态

---

## 13. Finder Context 设计

## 13.1 目标
获取“最近激活的 Finder 浏览目录”，作为默认推荐项。

## 13.2 读取策略
- 首版只读取 Finder 当前前台窗口的目录
- 当 Finder 成为前台应用时刷新
- dialog 被触发时再刷新一次
- 如果当前 Finder 选中的是文件，则使用其父目录

## 13.3 MRU 策略
- 保留最近 5 条 Finder context
- 相同 path 去重
- path 不存在则剔除
- 以 `activatedAt` 降序排列

## 13.4 失败回退
若 Finder context 不可用：
1. 使用 Recents 首项
2. 若无 recent，则只显示 Favorites
3. 若都无，则展示 empty state

---

## 14. Path Transfer 设计

## 14.1 目标
将 overlay 中选中的目录应用到当前 dialog，使用户无需重新点击层级。

## 14.2 实现策略
首版按“保守可用”原则：
- 优先支持标准系统 dialog
- 优先支持目录跳转
- 暂不追求文件高亮选中

## 14.3 建议步骤
Codex 先做可验证的两段式实现：

### 方案 A｜优先尝试 UI 级目录切换
- 定位 dialog 的路径输入 / Go to Folder 相关可交互元素
- 使用 AX 设置值或触发动作
- 提交目录路径

### 方案 B｜若 A 不稳，走保守 fallback
- 调起 dialog 内“Go to the folder”行为
- 注入目标目录字符串
- 确认进入该目录

> 注意：不要在文档里假装这一步已确定。它必须作为 Spike 验证项先做。

## 14.4 执行结果
- success：关闭 overlay，写入 recents
- failure：保留 overlay，显示非阻塞错误提示

---

## 15. Persistence 设计

## 15.1 首版存储策略
- MVP 可以先用 JSON file
- 若 Codex 能快速接入 SQLite/GRDB，则优先 SQLite
- 不允许把业务状态散落在 `UserDefaults`

## 15.2 数据要求
- Favorites 支持 orderIndex
- Recents 支持去重、更新次数、最后使用时间
- Settings 独立存储

## 15.3 推荐接口语义
- repository 返回 Domain Model
- store 只负责 IO
- use case 决定 merge / upsert 规则

---

## 16. 权限设计

## 16.1 需要的权限
- Accessibility
- Automation / Apple Events（与 Finder 通信）

## 16.2 权限状态
```swift
enum PermissionStatus {
    case allGranted
    case accessibilityMissing
    case automationMissing
    case bothMissing
}
```

## 16.3 降级行为
- 缺 Accessibility：不启用核心能力，仅显示引导页
- 缺 Automation：可运行 overlay，但无 Finder 默认推荐，仅显示 Favorites / Recents

## 16.4 Onboarding 原则
- 必须解释为什么需要权限
- 不得写模糊文案
- 明确说明“不开权限时哪些功能不可用”

---

## 17. 日志与诊断

## 17.1 日志要求
必须记录：
- app launch
- permission status
- dialog detected / hidden
- overlay shown / hidden
- finder context refresh success / fail
- path apply success / fail
- favorite add/remove
- recent upsert success / fail

## 17.2 日志级别
- info：正常关键流程
- warning：可恢复问题
- error：流程失败

## 17.3 不记录内容
- 不输出完整敏感路径到远端
- 本地 debug 日志可输出 path，但 release 需脱敏

---

## 18. 首版交互与排序规则

## 18.1 列表顺序
1. 最新 Finder Context（默认高亮）
2. 其他 Finder Context
3. Favorites
4. Recents

## 18.2 去重规则
- 相同 path 只保留最高优先级来源
- 优先级：Finder Context > Favorite > Recent

## 18.3 标题规则
- Finder Context：目录名
- subtitle：父路径
- Favorite：优先显示 aliasName
- Recent：显示最后一级目录名

---

## 19. 失败场景与回退策略

| 场景 | 处理 |
|---|---|
| 没有权限 | 显示 onboarding，不启动检测 |
| 检测不到 dialog | 不显示 overlay，写 warning 日志 |
| Finder context 获取失败 | 只显示 favorites / recents |
| 路径不存在 | 不执行 apply，提示路径已失效 |
| apply 失败 | 保留 overlay + toast |
| dialog 关闭 | 立即隐藏 overlay |
| 窗口移动 | 重新布局 |
| 前台 app 切换 | 清空当前 dialog 状态 |

---

## 20. 开发阶段

## Stage 0｜工程初始化
### 目标
建立可运行 Menu Bar 工程。

### 任务
- 创建 AppKit macOS 项目
- 配置菜单栏图标
- 搭目录结构
- 创建 Domain Model / Protocol 协议
- 创建 Logger / SettingsStore / AppBootstrap

### DoD
- App 能启动
- 菜单栏图标可见
- 能打开设置页
- 基础日志输出正常

---

## Stage 1｜Dialog Detection Spike
### 目标
验证是否能稳定识别标准 dialog 并获取 frame。

### 任务
- 实现 FrontAppMonitor
- 实现 WindowSnapshotProvider
- 实现 AXDialogInspector
- 输出 DialogContext
- 打印识别日志

### DoD
- 在 3 个以上 App 中检测到标准 dialog
- 能拿到稳定 frame
- dialog 关闭后状态能清理

---

## Stage 2｜Overlay Spike
### 目标
验证 overlay 可吸附、可跟随、可隐藏。

### 任务
- 创建 OverlayPanel
- 创建 OverlayLayoutEngine
- 根据 DialogContext 显示 overlay
- 监听目标窗口 frame 变化

### DoD
- overlay 可显示在 dialog 下方
- 窗口移动时能跟随
- dialog 消失时自动隐藏

---

## Stage 3｜Finder Context Spike
### 目标
验证可读取 Finder 当前浏览目录。

### 任务
- 实现 FinderAutomationAdapter
- 获取 Finder 当前目录 path
- 处理文件选中时取 parent path
- 实现 MRU cache

### DoD
- Finder 成为前台后能刷新 context
- dialog 触发时可拿到 Finder 最新 path

---

## Stage 4｜Path Transfer Spike
### 目标
验证目标目录可应用到当前 dialog。

### 任务
- 实现 DialogPathApplyAdapter
- 尝试至少两种应用方式
- 对 open/save/chooseDirectory 分别验证
- 输出失败原因日志

### DoD
- 至少在 2–3 个 App 中成功跳转目录
- 有明确 fallback 方案

---

## Stage 5｜P0 MVP 整合
### 目标
完成首版用户可用链路。

### 任务
- 接入 Favorites / Recents
- 实现默认推荐逻辑
- 实现键盘交互
- 完成权限引导
- 完成错误提示
- 完成最小设置页

### DoD
- 用户能在受支持 App 中完成路径直达
- Favorites / Recents 可持久化
- 权限缺失与失败提示清晰

---

## 21. Codex 必须遵守的实现顺序

1. **先做 Stage 0**，不要直接写一堆业务代码
2. **先做 Detection / Overlay / FinderContext / PathTransfer 四个 Spike**
3. **只有四个 Spike 过线后，才允许整合 MVP**
4. **P1/P2 只留协议，不写实现**
5. **每个 Stage 都要在 `Docs/spikes/` 下写一页结果记录**

---

## 22. 测试策略

## 22.1 单元测试
必须覆盖：
- Finder MRU 去重与排序
- Favorites 增删改查
- Recents upsert
- Overlay item merge / 去重
- 错误映射

## 22.2 集成测试
优先覆盖：
- dialog detected -> overlay shown
- Finder context available -> default item highlighted
- apply success -> recents updated
- dialog dismissed -> overlay hidden

## 22.3 手工回归矩阵
目标 App：
- Safari
- Chrome
- Notes
- TextEdit
- Obsidian

场景：
- Open file
- Save file
- Choose directory
- Cancel dialog
- dialog move / resize
- multi-monitor
- dark mode
- no permission
- Finder path invalid

---

## 23. 已知高风险点

1. **PathTransfer 是首版最大技术风险**
   - 不要假设它一定能一次做稳
   - 必须先 Spike

2. **不同 App 的 dialog 细节可能不同**
   - 首版只做白名单支持

3. **overlay 焦点管理容易把体验做坏**
   - 首版宁可保守，不要抢焦点

4. **Finder 上下文读取可能受权限或多窗口影响**
   - 首版只支持最近激活窗口路径

---

## 24. 白名单策略

当前仓库交付线只声明支持 Chrome 标准文件对话框：

- Chrome (`com.google.Chrome`)

Safari / Notes / TextEdit / Obsidian 保留为后续白名单扩展候选；未完成真机验收前，不写入当前首版承诺。若开发中发现 Slack、微信、飞书等可兼容，也只能作为附加结果记录，不写入本轮承诺。

---

## 25. Future Hooks（只留接口，不实现）

## 25.1 P1 Global Search Hook
保留：
- `GlobalSearchServing`
- `SearchResult`
- overlay 搜索框位

不实现：
- NSMetadataQuery 查询
- ranking engine
- file reveal

## 25.2 P2 Finder Overlay Hook
保留：
- `KeyboardInterceptServing`
- `CurrentFolderSearchServing`

不实现：
- CGEventTap
- Finder 焦点态判断
- 当前目录搜索 overlay

---

## 26. 交付物要求

Codex 最终必须提交：

1. 可运行 Xcode 工程
2. 目录结构符合本文档
3. Stage 0–5 的实现代码
4. `Docs/spikes/` 下每个 Spike 的验证记录
5. `Tests/Manual/RegressionChecklist.md`
6. `KNOWN_ISSUES.md`
7. `README.md`，包含：
   - 如何运行
   - 需要的权限
   - 首版支持范围
   - 当前限制

---

## 27. Codex 首条任务指令（可直接复制）

```text
你要实现一个 macOS AppKit Menu Bar 工具：Folderit。

当前只做 P0：
- 检测标准 Open / Save / Choose Directory dialog
- 在 dialog 下方显示 non-activating overlay
- 读取最近激活的 Finder 浏览目录
- 将该目录应用到当前 dialog
- 支持 Favorites / Recents
- 支持最小权限引导、基础日志、最小设置页

要求：
1. 技术栈固定为 Swift + AppKit。
2. 禁止引入 Electron/Tauri/Flutter。
3. 禁止使用 Finder Sync 作为核心实现。
4. 先按本文档搭工程骨架与协议层。
5. 先做四个 Spike：Dialog Detection / Overlay / Finder Context / Path Transfer。
6. 四个 Spike 验证通过后再整合 MVP。
7. 为 P1/P2 只预留协议，不写实现。
8. 每个 Spike 都要在 Docs/spikes/ 写结果记录。
9. 所有系统 API 封装在 service/adapter 层。
10. 所有失败路径都要有日志与回退。

请先完成：
- 工程初始化
- 目录结构
- Domain 模型与协议
- Stage 1 Dialog Detection Spike

完成后输出：
- 变更文件清单
- 运行方式
- 已验证结论
- 当前未解决问题
```

---

## 28. 最后结论

Folderit 首版的技术路线必须保持克制：

**Menu Bar App + Dialog Detection + Overlay + Finder Context + Path Transfer**

除此之外的东西，全部后置。

如果 Codex 在首轮就开始写 P1/P2，或者试图做 Finder 插件式增强，说明它已经偏离本文档。

