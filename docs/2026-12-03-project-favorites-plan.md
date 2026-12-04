---
template: doc
theme: paper
lang: zh
title: Folderit 项目收藏开发方案
file: folderit-favorites-dev-plan
---

**从设置的「收藏」标签页管理项目和目录。标准文件面板旁的搜索条右端提供「收藏」入口。选项目后，点目录即可在原面板定位。**

实现基线为 `origin/main` 的 `518ae63`。

## A 交付范围

| 操作 | 界面 | 结果 |
| --- | --- | --- |
| 随手加、取消 Pin | 文件面板搜索的目录行 | 该目录加入或移出「已钉住」。Pin 本机保存，可手动取消。基线的菜单栏用前五个 Pin 提供 Finder 直达。 |
| 配置项目收藏 | 设置 → 收藏标签页 | 一个项目包含任意位置的多个目录，顺序由用户设置。 |
| 前往收藏目录 | 搜索条 → 收藏 → 项目 → 目录 | 当前 Open、Save 或 Choose Directory 面板进入目标目录。最终提交由用户在原面板确认。 |

文件面板搜索按「已钉住」「Finder 窗口」「最近目录或搜索结果」分组。收藏按「项目 → 目录」两级浏览，用户选择目录后才定位。Finder 内输入搜索有单独的浮窗实例，按「当前文件夹」和「其他位置」搜索及选择 Finder 项目。收藏入口只放在附着标准文件面板的实例。

## B 设置界面

在现有 `NSToolbar` 中把「收藏」加在「定位与搜索」后面。工具栏顺序为「通用」「定位与搜索」「收藏」「外观」「权限」。收藏页在空配置时也可直接进入。左列列项目，右列列选中项目的目录。

设置内容宽度固定为 `SettingsMetrics.paneWidth`（540 pt）。收藏页沿现有回调上报内容高度，由窗口控制器按 160–640 pt 和可用屏幕高度裁定。项目和目录列表各自滚动。切换标签时用设置状态保留已选项目。

| 操作 | 提交规则 |
| --- | --- |
| 新建或改名 | 项目名去除首尾空白，须非空。本机范围内按不区分大小写校验重名。新项目可为空，供继续配置。 |
| 添加目录 | 用设置窗口的 `NSOpenPanel` 多选目录。只能选择普通目录。验证通过后按返回顺序追加。已存在的同路径项保留原顺序。任一新增目录校验失败时，可返回选择器重选，本批暂不写入。取消选择器即撤销这次添加。 |
| 编辑目录 | 短名为空时显示文件夹名。可通过「重新选择…」更新路径，保留条目 ID、顺序及短名。修改后仍按项目检查同路径。 |
| 排序及移除 | 项目和目录都支持「上移」「下移」，可用键盘操作。移除项目或目录只移除收藏配置。移除最后一个目录后，项目留在设置中。 |
| 保存与出错 | 已提交的操作立即保存。文本只在确认编辑后写入。校验失败保留待修改内容，保存失败保留上次成功的配置和顺序。 |

工具栏标题复用 `SettingsSection.title(in:)`。收藏页的操作、空态、错误和辅助功能文案通过 `FolderitLanguage` 查找。简中、英、日、韩、西、葡共用同一组翻译键。用户输入的项目名、目录短名和路径按原值显示。

打开目录选择器时，`AXDialogInspector` 排除与 Folderit 相同 PID 的窗口。试用面板由独立进程承载，按它自己的 PID 正常检测。收藏可在权限授予前配置。文件面板定位需要辅助功能权限。

## C 数据与存储

| 数据 | 字段和约束 |
| --- | --- |
| `FavoriteProject` | `id: UUID`、`name: String`、`directories: [FavoriteDirectory]`。项目数组按用户排序。 |
| `FavoriteDirectory` | `id: UUID`、`path: String`、`label: String?`。保存标准化后的绝对文件路径。目录数组按用户排序。 |

- `AppPreferences` 在当前应用的 `UserDefaults` 中用独立键 `favoriteProjects` 保存编码数据。载荷包含 `version = 1` 和有序项目数组。Pin 对应 `pinnedDirectories`，历史推荐列表中的 `FavoriteItem` 为平铺条目。
- 目录路径用 `standardizedFileURL.path` 比较，保留原大小写。项目内同路径只存一条，同一路径可加入其他项目或单独 Pin。持久化的 UUID 用于恢复选择。
- 启动时校验版本、ID、项目名及路径格式。项目 ID、项目名和同项目内的目录 ID、目录路径须满足唯一性规则。键未设置即为空配置。无法读取时在设置显示错误并停用编辑，保留原始数据。
- 设置提交给 `AppBootstrap`。整份配置先校验和编码，再写入偏好并发布给设置及浮窗。浮窗只读这份配置。有空项目时，仅展示含目录的项目。
- 以路径为目标。外接盘断开、共享位置不可达或目录迁移时保留记录，恢复后可重试，路径变更可在设置重选。启动和浏览列表只读配置，选择目录时才检查目标。

## D 浮窗状态与键盘

文件面板搜索条有可展示的项目时，在右端显示「收藏」。折叠态可以直接点击进入项目列表。项目页顶栏显示「返回搜索」和「筛选收藏项目」。目录页显示返回按钮与项目名。

| 当前视图 | 动作 | 结果 |
| --- | --- | --- |
| 折叠或普通搜索 | 点击「收藏」。已展开时也可用 Tab 聚焦后回车。 | 展开项目列表。已展开的搜索记录查询和高亮项。 |
| 项目列表 | 输入项目名或按 ↑↓。 | 本地按项目名片段筛选，保持设置顺序。无匹配时显示「没有匹配项目」。 |
| 项目列表 | 点击项目或对高亮行回车。 | 在同一位置打开目录列表，保留项目筛选词与高亮。 |
| 目录列表 | 点击目录或对高亮行回车。 | 选中该行，开始一次定位。成功后收起，失败留在当前项目。 |
| 项目或目录列表 | 激活顶栏返回按钮。 | 回到上一级，恢复关键词与仍存在的高亮项。 |
| 任意展开视图 | 浮窗持有键盘焦点时按 Esc，或切离宿主。 | Esc 收起并把焦点还给宿主。宿主切换或关闭时隐藏浮窗，清理该会话的浏览状态。 |

- 进入两级收藏列表时高亮第一项。筛选时优先保留仍可见的选择。用稳定 ID 或标准化路径恢复行。旧搜索结果消失时，按当前查询的默认规则选中。从折叠态进入收藏后，返回到空查询的普通搜索列表。
- 配置刷新时按 ID 读取当前项目。如果项目被移除或清空，返回项目列表。全部项目为空时回到普通搜索，收起「收藏」入口。
- Tab 顺序在对应页包含输入框或列表、可见的清除按钮和收藏或返回按钮。回车按当前焦点触发。中文输入法有标记文本时，方向键、回车和 Esc 先交给输入法。
- 双击 `⌥` 沿用文件面板浮窗的展开、收起开关。普通搜索按住 `⌥` 显示 `⌥1–⌥4` 速跳。收藏列表用点击、方向键和回车选择，速跳编号限定在普通搜索结果。
- 顶栏沿用 44 pt，首选宽 352 pt，列表区至多 300 pt。项目用 36 pt 单行带箭头。目录用 46 pt 双行，分别显示名称及路径。复用液态玻璃和系统辅助功能外观。
- 收藏按钮、清除按钮和提示各自占位。窄位优先显示操作按钮。折叠态按剩余宽度显示 `⌥⌥` 提示。自动跟随回显在收藏按钮左侧截断，点击收藏结束回显。
- 按 `SearchOverlayPlacement` 的上下、左右及靠左或居中规则跟随宿主。在 220 pt 窄位校验控件及本地化标题。路径保留能区分同名目录的信息。悬停和 VoiceOver 提供完整名称及路径。

## E 接入现有代码

| 位置 | 改动 |
| --- | --- |
| `Sources/FolderitDomain/Models/` | 新建 `FavoriteProject.swift`，定义两级配置模型。模型使用 `Codable`、`Equatable`、`Identifiable` 和 `Sendable`。 |
| `Sources/FolderitApp/App/Boot/AppPreferences.swift` | 增加 `loadFavoriteProjects()` 和 `saveFavoriteProjects(_:)`。载荷版本与编解码留在这一层。 |
| `Sources/FolderitApp/App/Settings/` | `SettingsSection` 增加 `.favorites` 和本地化标题，现有 `NSToolbarDelegate` 通过 `allCases` 注册。`SettingsContent` 按 `selectedSection` 加分支。`FavoriteProjectsSettings.swift` 实现收藏页，由 `SettingsWindowController` 展示选择器并提交配置。 |
| `Sources/FolderitDomain/Resources/` | 六份 `Localizable.strings` 补齐 `settings.tab.favorites` 和 `favorites.*`。覆盖工具栏、编辑动作、空态、失败提示及辅助功能标签。 |
| `Sources/FolderitApp/App/Boot/AppBootstrap.swift` | 启动时读配置。设置保存后把快照发布给设置及文件面板浮窗。把收藏目录操作接给 `DialogSearchSession`。 |
| `Sources/FolderitServices/Overlay/` | `SearchOverlayController` 持有浏览页与上一级选择。`SearchOverlayContent` 增加项目行与收藏目录行。复用 `SearchOverlayPlacement`、选中底托和 `SearchResultCell` 的 `allowsPin`。 |
| `Sources/FolderitApp/App/Boot/DialogSearchSession.swift` | 统一接收定位意图。选择收藏时取消未完成的自动跟随。保持定位任务串行、按 `DialogContext.id` 隔离。把搜索和定位状态独立交给浮窗。 |
| `Sources/FolderitServices/PathTransfer/PathTransferService.swift` | 在通用定位入口中增加仅目录的校验。目标通过校验后复用现有路径应用和校验流程。 |
| `Sources/FolderitServices/DialogDetection/AXDialogInspector.swift` | 按当前进程 PID 排除设置中的目录选择器，防止附着浮窗或触发自动定位。 |

浮窗用 `.search`、`.favoriteProjects`、`.favoriteProject(id)` 表达浏览页。项目行用 ID 选中，目录行用路径定位，方向键跳过分组标题。回车和点击走同一激活入口。项目只打开目录列表。收藏目录复用结果行外观，只提供定位动作。

把收藏快照及目录激活回调接到 `AppBootstrap` 的文件面板浮窗。入口检查 `DialogContext`。普通选中继续用 `onSelect(URL)`，Finder 内搜索通过自己的 `onSelect` 与 `onPreview` 处理选中和预览。收藏的目录操作进入 `DialogSearchSession`。

`DialogSearchSession` 持有普通搜索词和定位任务。按项目名筛选由浮窗本地执行。Finder 窗口、最近目录和 Spotlight 的更新只刷新文件面板的普通搜索快照。自动跟随回显仍由 `onAutoApplied` 触发。返回搜索时按最新快照恢复高亮。

在搜索条点击处理里区分搜索区与收藏、返回、清除按钮。按钮各自处理点击，避免展开后同一点击落到列表。按当前页更新标题区、清除按钮行为和本地化文案。宿主移动时重排当前视图。

## F 定位确认和异常恢复

- `AppBootstrap` 按请求类型调用 `PathTransferService`。收藏请求附带项目、目录身份及 URL，只接受仍为普通目录的文件 URL。如果旧路径已变成同名文件，定位请求当场失败。
- 定位期间显示「正在定位…」。收藏行只提交一次请求，并暂停页面切换。进入下一层时忽略同一次按键的重复回车。路径应用前复核当前宿主、面板和任务。宿主切换、关闭或取消后丢弃迟到结果。
- 使用现有 `releaseKeyboard()` 和 `onApplied`。系统面板确认目标目录后收起浮窗。Save 保留已输入的文件名，打开、选取或保存由用户确认。
- 目录不可用时提示「无法前往此目录」。接回磁盘后可再次选择，也可到「设置 → 收藏」重新选择路径。保留项目和高亮行。已经交还键盘时，由用户再次点击浮窗继续操作。
- 定位反馈只显示在发起它的页面。权限或宿主错误显示相应原因。日志只使用错误类别和耗时，收藏的名称与路径留在本机配置中。

## G 开发顺序

1. 实现数据模型、偏好读写和原生工具栏的「收藏」标签。验证标签切换及重启恢复。
2. 接入收藏入口、本地化和两级浏览。验证选择与布局，以及两种搜索入口各自的键盘行为。
3. 接入目录定位与错误反馈。验证原面板切换目录，失败时可重试。
4. 跑回归并打包。补充 README 用法、交互说明与验收记录。

部署目标为 macOS 14，Swift 6 代码按项目要求用 Xcode 26 或更新版本构建。在「设置 → 收藏」新建项目并加入两个不同位置的目录。重启后从 Open 面板点击其一，核对实际路径。

## H 自动测试

| 测试位置 | 覆盖项 |
| --- | --- |
| 新增 `FavoriteProjectsTests` | 独立 `UserDefaults` suite 读写往返。覆盖空配置、顺序、重复路径、无效数据和未知版本。验证失败时保留原值，Pin 与收藏可独立增删。 |
| `SettingsWindowStateTests` | 覆盖五个标签的顺序、工具栏 ID 映射、标题和内容高度。空配置可直接进入收藏。切换标签再回来仍可编辑原项目。 |
| `LocalizationTests` | 六种语言的新增键一致。检查标签、提示、辅助功能文案及带项目名的占位参数。 |
| `SearchOverlayTests` | 入口显示、项目过滤、返回恢复、横向和窄位几何。原生用例覆盖 `⌥⌥` 提示、回显和清除按钮，检查普通搜索速跳及收藏页选中。 |
| `FinderTypeSearchTests` | 覆盖 Finder 搜索没有收藏入口，首键接力、预览、选择和原有搜索分组可用。 |
| `DialogSearchSessionTests` | 收藏选择只定位一次，手动导航优先。迟到的普通搜索结果、宿主变更和取消处理正确。失败反馈留在发起页。 |
| `PanelDestinationTests` | 收藏目标为目录时 `selection` 为空。缺失或替换为常规文件时失败。原 Spotlight 文件、应用包及 Save 的选择语义通过回归。 |
| `DialogDetectionTests` | 设置选择器所在 PID 被排除，独立试用面板和外部宿主保持可识别。 |

先运行相关测试，再执行 `swift test`。有图形会话时运行 `FOLDERIT_LIVE_OVERLAY=1 swift test --filter SearchOverlayTests`。最后执行 `scripts/package.sh --universal --archive` 验证正式构建产物。

## I 真机验收

| 场景 | 通过依据 |
| --- | --- |
| 设置标签页与重启 | 从原生工具栏直接切换收藏。检查 540 pt 宽度下的工具栏及多目录滚动，包含较长语言标签。取消选择器后收藏配置保留，选择器上无附着浮窗。重启后数据和顺序恢复。 |
| Open、Save、Choose Directory | 用独立 `Tests/Manual/PanelHost.swift` 核对实际 `directory`、`name` 和 `completed`。至少再用 Chrome Open 与文本编辑 Save 验证。定位后保留面板，Save 文件名保持原值。 |
| 布局与键盘 | 检查上下贴靠、左右贴靠、水平居中及 220 pt 窄位。检查 `⌥⌥` 展开与收起、普通结果的 `⌥1–⌥4`、跟随回显、Tab 和输入法。用深色、高对比度及 VoiceOver 核对路径和焦点。 |
| 失效及恢复 | 拔掉目录所在外接盘、替换收藏路径或切换宿主。验证清楚的失败提示、配置保留和重新选择。恢复目标后可再次定位。 |
| Pin、Finder 与权限 | 同目录可分别用 Pin 和收藏。检查菜单栏读取 Pin。检查 Finder 内输入搜索与预览，并在关闭 Finder 自动化后用已授予的辅助功能完成收藏定位。 |

每条真机记录包括 macOS、应用版本、面板种类、预期与实际路径、最终提交状态。按 `docs/VERIFICATION_CHECKLIST.md` 记录通过项和未执行项。以宿主面板观测结果作为定位依据。
