<img src="docs/images/folderit.png" alt="" width="72">

# Folderit

在 Finder 中找到的目录，打开或保存文件时直接用。

Folderit 是一款 macOS 14 及以上版本的菜单栏工具。比如，你刚在 Finder 里看完一组照片，切回浏览器上传时，系统文件面板会自动定位到那个目录。选哪张照片、是否上传，仍由你在浏览器中确认。

![Folderit 演示：打开 Finder 目录，文件面板自动跟随，再搜索并定位文件](docs/images/folderit-demo.gif)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/search-dark.png">
  <img src="docs/images/search-light.png" width="352" alt="在示例目录中搜索“设计”，当前打开的 Finder 目录排在 Spotlight 匹配项上方">
</picture>

## 从源码开始

需要一台 Mac 和带 Swift 6 的 Xcode 工具链。在项目根目录运行以下命令。引导演示已预渲染，构建应用无需安装 Node.js。

```sh
scripts/package.sh
open -R dist/Folderit.app
```

在 Finder 中将生成的 **Folderit.app** 放进「应用程序」，再双击打开。先确定安装位置，再授权，方便以后在系统设置中找到同一份应用。

后续本机更新使用 `scripts/package.sh --universal --update-local`。脚本会签名、覆盖安装并启动新版。[本机更新说明](docs/README.md#更新本机安装)

## 首次使用

<img src="docs/images/onboarding.png" width="600" alt="Folderit 首次使用窗口展示 Finder 目录如何跟随到文件面板，并提供辅助功能和 Finder 自动化的授权入口">

1. 在引导中允许「辅助功能」。Folderit 用这项权限识别系统文件面板，并在面板内切换目录。
2. 允许「Finder 自动化」即可跟随最近使用的 Finder 目录。也可稍后连接 Finder，先用搜索。
3. 在 Finder 中打开一个目录，回到 Folderit 点「打开试用面板」。你也可以在文本编辑中按 **⌘O** 试用。
4. 点击面板旁的搜索框，依次查看已钉住、当前 Finder 窗口和最近用过的目录。悬停目录行后点击右侧图钉即可钉住，再点实心图钉取消。
5. 输入名称，最近目录的位置会显示 Spotlight 搜索结果。已钉住目录保留在顶部，匹配的窗口目录排在第二栏。按 **↑ / ↓** 选择，**Return** 定位，**Esc** 收起。

保存文稿时，选中搜索结果只改变保存位置，已填的文件名会保留。可以在设置中检查权限、切换自动定位、设置登录时启动、隐藏菜单栏图标或选择外观。菜单栏图标隐藏后，从 Finder 或 Spotlight 打开 Folderit 即可回到设置。

## 兼容性与隐私

Folderit 通过 macOS 的辅助功能、Finder 和 Spotlight 在本机工作。搜索覆盖当前用户有权访问且已建立索引的位置。Chrome、文本编辑和独立 AppKit 宿主的标准面板已有分场景实测记录。自绘文件选择器不在当前支持范围内。

[0.3.0 使用体验验收](docs/verification/2026-12-02-product-experience.md) · [开发与验证](docs/README.md) · [兼容性实测](docs/verification/2026-11-28-mvp.md) · [Apache License 2.0](LICENSE)
