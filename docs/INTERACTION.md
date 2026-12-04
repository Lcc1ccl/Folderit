# 引导与动效

打开文件面板时，用户已经在做另一件事。Folderit 的反馈要说明目录发生了什么变化，并让用户继续使用原应用。

| 位置 | 交互约定 | 参考 |
|---|---|---|
| 首次使用 | 欢迎页可切换打开面板定位和 Finder 文件夹内搜索两段实录，引导窗口整页显示。播放器支持暂停、跳幕和重播。按回车进入权限页，授予辅助功能后可打开系统文件面板试用。 | [Raycast 上手流程](https://pageflows.com/post/desktop-web/onboarding/raycast/) |
| 菜单栏与设置 | 菜单顶部显示当前状态。黄色表示仅激活搜索窗口，绿色表示 Finder 自动跟随中，红色表示等待授予系统权限。点击状态直达设置中的「权限」标签页。设置页使用原生玻璃开关，并支持调节液态玻璃透明度、浮窗横向位置、自动定位回显与双击 `⌥` 开关。使用指南可在「关于 Folderit」打开。 | [Default Folder X 用户手册](https://www.stclairsoft.com/DefaultFolderX/guide/EN.pdf) |
| 搜索位置 | 点击搜索框或双击 `⌥⌥` 唤醒浮窗，展开后按住 `⌥` 显示 `⌥1–⌥4` 速跳角标。输入时保留选中行和所在路径。方向键切换，回车应用，Esc 退回宿主面板。 | [Raycast 文件搜索](https://manual.raycast.com/file-search) |
| 浮窗 | 采用 `NSGlassEffectView` 受控液态玻璃胶囊表面（开启降低透明度时回退不透明底色）。自动定位后展示 1.4 秒跟随回显，展开与选中底托保留零延迟热区并配合轻量弹簧滑移。 | [CleanShot X Quick Access Overlay](https://cleanshot.com/features#quick-access-overlay) |
| 权限与错误 | 用状态文字和操作按钮说明结果。点击授权帮助整行即可展开或收起。开启「减弱动态效果」后，每段实录均可手动翻看三张分镜。 | [Apple Human Interface Guidelines · Motion](https://developer.apple.com/design/human-interface-guidelines/motion) |

打开面板实录展示打开文件选择窗口、自动定位和手动搜索。Finder 实录从在文件列表键入文件名开始，按回车后随文件高亮显示选中结果。

[重新渲染演示](../tools/onboarding-film/README.md) · [产品交互约定](PRD.md)
