# 首次使用演示

两段影片来自真实 macOS 上的 Finder、系统「打开」面板和 Folderit 浮窗。Remotion 用窗口取景、平滑放大和高亮标出关键操作。两段均为 1440 × 810、30 fps。

| 视频 | 实际操作 |
|---|---|
| 打开面板定位 · 8.4 秒 | 在 Chrome 打开 [Squoosh](https://squoosh.app/) 并点击选图。文件面板从 `Downloads` 自动定位到 Finder 的 `Assets`，两处目录同时高亮。在 Folderit 搜索 `Demo/Final`，回车进入目录，再选择 `cover.png`。片尾显示 Squoosh 的压缩结果。 |
| Finder 文件夹内搜索 · 8.8 秒 | 在 `Aster Studio` 的 Finder 文件列表直接输入 `poster-web`，按回车在当前文件夹选中 `poster-web.png`。 |

`public/live/` 保存实录素材。打开面板实录使用独立演示卷 `/Volumes/Demo`，保留 Finder 和文件面板的原生侧栏。自动定位以权限已授予、自动定位已开启且 Finder 目录可用为前提。Finder 实录使用已启用的 Finder 键入搜索。

## 修改和预览

```sh
npm ci
npm run studio
```

在 `src.tsx` 调整取景和按键提示，在 `timeline.json` 调整分幕与静态取帧。Swift 播放器的 `GuideClip` 记录每幕开头与静态分镜时间。

## 导出到应用

在有 Swift 工具链的 Mac 上运行：

```sh
npm run render
```

脚本校验视频和各自的四张静态帧，再写入 `scripts/resources/Guide/`。运行 `npm run render -- --dialog` 可单独导出打开面板视频。可通过 `REMOTION_BROWSER_EXECUTABLE` 指定 Chromium 可执行文件。构建应用后，在「使用指南…」切换两段短片可检查暂停、跳幕、重播及减弱动态分镜。

[播放器实现](../../Sources/FolderitApp/App/Experience/SetupFlowDemo.swift) · [Remotion 渲染命令](https://www.remotion.dev/docs/cli/render) · [Remotion 工具许可](https://www.remotion.dev/docs/license)
