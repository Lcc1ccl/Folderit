# 首次使用演示

这是 Folderit 引导窗口中播放的三幕 Remotion 短片。第一幕在 Finder 中聚焦「项目素材」，第二幕让系统文件面板跟到该目录，最后一幕示范手动搜索和回车选中。所有窗口、图形和示例文件名都由本项目绘制。

## 修改和预览

在本目录安装锁定的创作工具，然后打开 Remotion Studio。

```sh
npm ci
npm run studio
```

在 `src.tsx` 中修改构图、文案和动作。时间轴为 30 fps，共 321 帧。调整分幕时，请一起检查 Swift 播放器的阶段字幕和三张静态分镜的取帧位置。

## 导出到应用

```sh
npm run render
```

导出脚本将 H.264 视频和三张静态分镜写入 `scripts/resources/Guide/`。已有 Chromium 的机器可通过 `REMOTION_BROWSER_EXECUTABLE` 指定可执行文件。直接构建 Folderit 会使用仓库中的这些素材。

打开「使用指南…」可检查字幕、暂停、重播和系统「减弱动态效果」下的逐步浏览。播放器使用 AVFoundation，在本机读取素材。

[Remotion 渲染命令](https://www.remotion.dev/docs/cli/render) · [Folderit 播放器](../../Sources/FolderitApp/App/Experience/SetupFlowDemo.swift)

Remotion 仅用于创作和重新渲染。维护者可按团队情况查阅其[工具使用许可](https://www.remotion.dev/docs/license)。
