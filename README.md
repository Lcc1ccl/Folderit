<p align="center">
  <img src="docs/images/folderit.png" alt="" width="96">
</p>

<h1 align="center">Folderit</h1>

<p align="center"><strong>在 Finder 找到的文件夹，打开或保存文件时接着用。</strong></p>
<p align="center">macOS 14 或更新版本 · Apple 芯片与 Intel Mac</p>

<p align="center">
  <a href="#安装">安装</a> ·
  <a href="#快速上手">快速上手</a> ·
  <a href="https://github.com/Lcc1ccl/Folderit/issues">反馈问题</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="scripts/resources/Guide/completed.png">
    <img src="docs/images/folderit-demo.gif" width="720" alt="在 Finder 打开项目文件夹，系统打开面板自动切换到该目录，随后用 Folderit 搜索并选中文件">
  </picture>
</p>

刚在 Finder 里看完一组照片？切到浏览器上传时，Folderit 会把系统文件面板带到同一个文件夹。你可以直接选照片，或在面板旁搜索文件名。

## 功能

- **跟随 Finder。** 新打开的标准文件面板自动定位到最近聚焦且仍然打开的 Finder 文件夹。
- **常用位置。** 展开搜索框即可访问已钉住的文件夹、Finder 窗口和最近目录。
- **在面板内找文件。** 用 Spotlight 按名称搜索，选中结果后跳到对应位置。在保存面板里切换位置时，已输入的文件名会保留。
- **在 Finder 中键入搜索。** 直接搜索当前文件夹，并查看 Spotlight 找到的其他位置。

## 安装

### 下载试用构建

登录 GitHub，打开 [macOS Build](https://github.com/Lcc1ccl/Folderit/actions/workflows/macos.yml?query=branch%3Amain+is%3Asuccess)，进入最近一次通过的构建，在 **Artifacts** 下载 **Folderit-…-macOS-universal.zip**。解压后，将 **Folderit.app** 移到「应用程序」再打开。

CI 试用包使用 ad hoc 签名，未经过 Apple 公证。若 macOS 阻止打开，可以在自己的 Mac 上从源码构建。

### 从源码构建

需要 Xcode 26 或更新版本。演示素材已预渲染，构建应用无需 Node.js。

```sh
git clone https://github.com/Lcc1ccl/Folderit.git
cd Folderit
scripts/package.sh
open -R dist/Folderit.app
```

在 Finder 中把生成的 **Folderit.app** 移到「应用程序」后打开。macOS 会按所使用的应用副本记录授权。

## 快速上手

1. 在欢迎页点击**继续**，授予**辅助功能**权限，让 Folderit 识别标准文件面板并在其中定位。
2. 点击**连接 Finder**，允许 Folderit 读取当前打开的文件夹。也可以稍后连接，先用面板搜索。
3. 在 Finder 中打开一个文件夹，再点击引导里的**打开试用面板**。也可切到文本编辑，按 <kbd>⌘</kbd><kbd>O</kbd> 打开系统面板。

展开面板旁的搜索框，输入名称后按 <kbd>↑</kbd> / <kbd>↓</kbd> 选择，按 <kbd>↩</kbd> 定位，按 <kbd>Esc</kbd> 收起。悬停文件夹行即可点击图钉。最后仍在原面板确认打开或保存。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/search-dark.png">
  <img src="docs/images/search-light.png" width="352" alt="搜索结果按已钉住、Finder 窗口和 Spotlight 匹配分组">
</picture>

从菜单栏打开 Folderit 菜单，点顶部的状态标签可直达设置中的「权限」标签页。在设置中可调整自动定位、窗口跟随位置、登录时启动和外观。搜索浮窗默认贴在文件对话框的左上或左下，选「横向（左右）」可改为贴在左侧或右侧。隐藏图标后，从 Finder 或 Spotlight 打开 Folderit 即可回到设置。

Finder 内的搜索默认开启。授予辅助功能和 Finder 自动化权限后，在普通文件夹的文件区键入名称；可在「设置 → 通用」关闭「在 Finder 中直接输入搜索」。悬停可预览当前文件夹中的项目，点击或按回车可在原标签页选中结果。

在「设置 → 通用 → 语言」可选择简体中文、英语、韩语、日语、西班牙语或葡萄牙语。默认「跟随系统」，使用 macOS 首选语言中的第一个受支持语言；没有匹配时使用英语。

## 兼容性与隐私

Folderit 支持 macOS 标准的打开、保存和选择文件夹面板。Chrome、文本编辑和独立 AppKit 测试应用已有实测记录。第三方应用的自绘文件选择器可能不受支持。详见[标准面板兼容性记录](docs/verification/2026-11-28-mvp.md)。

Finder 位置读取、Spotlight 查询和文件定位都在本机完成。Finder 内搜索直接读取当前文件夹的子项。其他位置的结果取决于 macOS 索引和文件访问权限。文件面板还会按允许的类型筛选。

## 开发与反馈

欢迎提交问题或改进建议。报告兼容性问题时，请附上 macOS 版本、应用名称和面板类型。

[构建、测试与签名](docs/README.md) · [GitHub Issues](https://github.com/Lcc1ccl/Folderit/issues)

## 许可证

[Apache License 2.0](LICENSE)
