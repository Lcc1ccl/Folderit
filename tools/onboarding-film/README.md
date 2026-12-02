# 首次使用演示

引导短片使用 macOS 上实际采集的 Finder 窗口、系统「打开」面板与 Folderit 搜索浮窗。Remotion 负责剪辑、取景与按键提示。影片为 960 × 540、30 fps，共 16 秒。

| 时间 | 实际操作 |
|---|---|
| 0–4 秒 | 在 Finder 选中「项目素材」，按 ⌘↓ 打开。可以看到目录内的文件。 |
| 4–9 秒 | 打开系统文件面板。Folderit 自动将面板从「收件箱」定位到「项目素材」。画面保留了系统「前往文件夹」转场。 |
| 9–16 秒 | 点击附着的 Folderit 搜索框，输入 `folderit.png`。按回车后，面板进入 `images` 并选中文件。最后的「打开」留给用户确认。 |

取景素材在 `public/captures/`。两段目录切换短片来自真实面板的连续窗口采集，保留了操作的相对时间。开始和结束镜头适当停留，便于辨认目录与文件名。搜索近景单独采集自当前原生浮窗与实际 Spotlight 查询，按实测位置与面板合成。画面中遮盖了本机路径的私人前缀和侧栏个人项目。

## 修改和预览

在本目录运行以下命令启动 Remotion Studio。

```sh
npm ci
npm run studio
```

在 `src.tsx` 调整镜头，在 `timeline.json` 调整帧率、分幕及静态取帧。时间轴改动后，同步检查 Swift 播放器的字幕切换与分镜恢复时间。

## 导出到应用

在有 Swift 工具链的 Mac 上运行以下命令。

```sh
npm run render
```

脚本导出 H.264 影片、三张「减弱动态效果」分镜和一张片尾定格。五项素材通过校验后，一起写入 `scripts/resources/Guide/`。可通过 `REMOTION_BROWSER_EXECUTABLE` 指定现有 Chromium 可执行文件。

构建应用时直接使用已导出的素材。打开菜单栏的「使用指南…」可检查暂停、继续、重播及减弱动态分镜。[播放器实现](../../Sources/FolderitApp/App/Experience/SetupFlowDemo.swift) · [Remotion 渲染命令](https://www.remotion.dev/docs/cli/render) · [Remotion 工具许可](https://www.remotion.dev/docs/license)
