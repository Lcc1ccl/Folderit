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

## 打开面板定位

在 Finder 打开 `Assets` 后，浏览器的文件面板从 `Downloads` 自动跳到 `Assets`。随后可用浮窗搜索其他目录。

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="scripts/resources/Guide/stage-2.png">
    <img src="docs/images/finder-to-panel.webp" width="760" alt="浏览器的打开面板从 Downloads 自动跳到 Finder 正在显示的 Assets 目录。">
  </picture>
</p>

## Finder 文件夹内搜索

在 Finder 的文件列表中直接键入 `poster-web`，按回车在当前文件夹选中 `poster-web.png`。

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="scripts/resources/Guide/finder-completed.png">
    <img src="docs/images/finder-search.webp" width="760" alt="在 Finder 的文件列表直接输入 poster-web，按回车选中 poster-web.png。">
  </picture>
</p>

## 功能

- **跟随 Finder。** 新打开的标准文件面板自动定位到最近聚焦且仍然打开的 Finder 文件夹。
- **常用位置。** 展开搜索框即可访问已钉住的文件夹、Finder 窗口和最近目录。
- **在面板内找文件。** 用 Spotlight 按名称搜索，选中结果后跳到对应位置。在保存面板里切换位置时，已输入的文件名会保留。
- **在 Finder 中键入搜索。** 直接搜索当前文件夹，并查看 Spotlight 找到的其他位置。

## 安装

安装包发布后，可从 [GitHub Releases](https://github.com/Lcc1ccl/Folderit/releases) 下载 `Folderit-<版本>-macOS-universal.zip`。解压后，将 **Folderit.app** 移到「应用程序」再打开。没有可下载的版本时，可按下文从源码构建。

下载包使用 ad hoc 签名，未经 Apple 公证。若 macOS 提示无法验证开发者，确认下载来源后，可在「系统设置 → 隐私与安全性」选择「仍要打开」。更新时先退出 Folderit，再下载并替换旧版。macOS 可能要求重新授权。[Apple 的打开说明](https://support.apple.com/zh-cn/102445)

### 从源码构建

使用包含 macOS 26 SDK 的 Xcode 构建，CI 使用 Xcode 26.3。演示素材已预渲染，构建应用无需 Node.js。

```sh
git clone https://github.com/Lcc1ccl/Folderit.git
cd Folderit
scripts/package.sh
open -R dist/Folderit.app
```

在 Finder 中把生成的 **Folderit.app** 移到「应用程序」后打开。macOS 会按所使用的应用副本记录授权。

## 快速上手

1. 首次打开时，可在欢迎页切换「打开面板定位」和「Finder 文件夹内搜索」两个演示。点击**继续**，授予**辅助功能**权限，让 Folderit 识别标准文件面板并在其中定位。
2. 点击**连接 Finder**，允许 Folderit 读取当前打开的文件夹。也可以稍后连接，先用面板搜索。
3. 在 Finder 中打开一个文件夹，再点击引导里的**打开试用面板**。也可切到文本编辑，按 <kbd>⌘</kbd><kbd>O</kbd> 打开系统面板。

<img src="docs/images/onboarding.png" width="720" alt="Folderit 实际欢迎窗口。左侧是应用简介，右侧可切换打开面板定位和 Finder 文件夹内搜索演示。">

点面板旁的搜索框，或快速按两次 <kbd>⌥</kbd> 展开。输入名称后按 <kbd>↑</kbd> / <kbd>↓</kbd> 选择，按 <kbd>↩</kbd> 定位，按 <kbd>Esc</kbd> 收起。悬停文件夹行即可点击图钉。最后仍在原面板确认打开或保存。

### 在 Finder 中搜索

授予辅助功能和 Finder 自动化权限后，在普通文件夹的文件区直接键入名称。悬停可预览当前文件夹中的项目，点击或按回车可在 Finder 中选中结果。此功能默认开启，可在「设置 → 定位与搜索」中关闭。

### 设置

点击菜单栏中 Folderit 菜单顶部的状态标签，可直接打开「权限」页。「定位与搜索」可调整自动定位、目录提示和双击 Option，「外观」可调整主题与浮窗贴靠位置。要重看演示，可从菜单栏选择「使用指南…」，或在设置的「关于」页打开。

「通用」提供登录时启动、菜单栏图标和语言设置。隐藏菜单栏图标后，从 Finder 或 Spotlight 打开 Folderit 即可回到设置。支持简体中文、英语、韩语、日语、西班牙语和葡萄牙语。默认跟随 macOS 首选语言，没有匹配时使用英语。

## 兼容性与隐私

Folderit 支持 macOS 标准的打开、保存和选择文件夹面板。Chrome、文本编辑和独立 AppKit 测试应用已有实测记录。第三方应用的自绘文件选择器可能不受支持。详见[标准面板兼容性记录](docs/verification/2026-11-28-mvp.md)。

Finder 位置读取、Spotlight 查询和文件定位都在本机完成。Finder 内搜索直接读取当前文件夹的子项。其他位置的结果取决于 macOS 索引和文件访问权限。文件面板还会按允许的类型筛选。

## 开发与反馈

欢迎提交问题或改进建议。报告兼容性问题时，请附上 macOS 版本、应用名称和面板类型。

[构建、测试与签名](docs/README.md) · [GitHub Issues](https://github.com/Lcc1ccl/Folderit/issues)

## 许可证

[Apache License 2.0](LICENSE)
