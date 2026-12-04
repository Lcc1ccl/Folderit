# 开发与验证

安装和基础用法见[项目首页](../README.md)。应用使用 Swift 6、AppKit 和 SwiftUI，部署目标为 macOS 14。

## 在本机运行

```sh
swift test
scripts/package.sh
open dist/Folderit.app
```

主程序默认常驻菜单栏。点菜单栏图标可查看跟随状态、打开设置或退出。在「设置 → 关于」可重看使用指南。权限状态在引导或设置打开时自动更新，回到 Folderit 时也会立即检查。隐藏菜单栏图标后，从 Finder 或 Spotlight 打开 Folderit 可回到设置。

| 遇到的情况 | 操作 |
|---|---|
| 系统设置里找不到 Folderit | 前往系统设置的隐私设置，进入辅助功能权限列表，点加号，选择刚刚运行的 Folderit.app。引导中的授权帮助可在 Finder 中显示这份应用。 |
| 想使用 Finder 目录 | 在引导或设置中点「连接 Finder…」。若曾拒绝，权限行会提供「打开系统设置…」，可在「自动化」的 Folderit 项下启用 Finder。 |
| 可以搜索，文件面板仍留在原位置 | 在 Finder 打开一个普通文件夹，检查「自动定位到 Finder 目录」和两项权限，然后打开新的文件面板。每个面板只自动定位一次。 |
| 全局搜索缺少某个文件 | 先确认 Spotlight 能搜到该文件。目录选择面板只显示目录，打开面板还受宿主的文件类型规则约束。 |

macOS 27.2.1 简体中文的辅助功能授权路径是「隐私与安全 → 设备控制和数据访问」。旧版系统可能显示「隐私与安全性 → 辅助功能」。[Apple 的隐私设置说明](https://support.apple.com/zh-cn/guide/mac-help/mchl211c911f/27/mac/27)

在项目根目录执行 `swift run FolderitApp` 会生成独立的开发应用，名称为 Folderit Dev，权限需要单独授予。测试日常使用或升级时请打开正式应用包。

在已开启索引的 Mac 上运行以下命令可验证实际 Spotlight 查询。

```sh
FOLDERIT_LIVE_SEARCH=1 swift test --filter FinderSearchMVPTests
```

## 构建应用包

默认构建当前 Mac 架构的 Release 应用，使用 ad hoc 本机签名。以下命令生成同时支持 Apple 芯片与 Intel 架构的应用包和 ZIP。

```sh
scripts/package.sh --universal --archive
```

产物写入 `dist/`。脚本会校验架构和签名，再解压 ZIP 复核签名并输出 SHA-256。独立构建可通过 `FOLDERIT_BUILD_DIR` 与 `FOLDERIT_OUTPUT_DIR` 指定构建缓存和产物目录。图标可用 `scripts/artwork/regenerate.sh` 从仓库内的矢量绘制代码重新生成。

### GitHub Actions 构建

[macOS Build](https://github.com/Lcc1ccl/Folderit/actions/workflows/macos.yml) 在 `main` 更新、指向 `main` 的 PR 和手动运行时执行 Swift 测试并构建 Universal ZIP。`main` 的成功运行会上传 ZIP 到 **Artifacts**，保留 30 天。

推送形如 `v1.0.0` 的 tag 后，工作流会在 GitHub 托管的 macOS 运行器重新测试和打包，校验 tag 与应用版本一致，再将同一份通用 ZIP 发布到 GitHub Releases。发新版本时，在 [ManagedAppBundleDescriptor.swift](../Sources/FolderitServices/AppRuntime/ManagedAppBundleDescriptor.swift) 修改版本号并递增构建号，推送代码后为该提交创建并推送对应的 tag。当前自动发布的 ZIP 使用 ad hoc 签名，未经 Apple 公证，安装后需手动更新。

### 更新本机安装

合并工作树后，先运行相关检查，再执行以下命令打包、更新并启动本机版本。核对安装版本、签名和运行状态后交用户验收。

```sh
scripts/package.sh --universal --update-local
```

本机更新使用钥匙串中唯一的 Apple Development 签名身份。有多个身份时，用 `SIGN_IDENTITY` 指定当前安装使用的身份。脚本校验新旧签名身份的兼容性，原位更新 `~/Applications/Folderit.app` 并启动。新包写到 `dist/Folderit-current.zip`。更新成功后，只保留 `~/Library/Application Support/Folderit/Rollback/Folderit-previous.zip` 作为回退包。

设置中的「自动检查更新」默认开启，应用启动时检查，此后每 24 小时检查一次。也可以在「软件更新」中手动检查，发现新版后点「安装并重启」。下载完成后，应用校验包的 SHA-256 和签名，再原位安装。新版启动失败时恢复上一版。

要单独准备一个由应用发现的本机版本，运行 `scripts/package.sh --universal --publish-local`。本机发布包和清单位于 `~/Library/Application Support/Folderit/Updates/Current/`，脚本自动递增构建号。`FOLDERIT_OUTPUT_DIR` 如有指定，需与本机更新目录在同一卷上。

从 ad hoc 签名首次切换到 Apple Development 后，macOS 可能要求重新授予已有权限。之后的更新用兼容的签名要求，让系统识别同一个应用并沿用授权。[Apple 签名要求说明](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)

### Developer ID 签名与公证

应用内更新需要使用 Developer ID 签名的公证包与 `release.json`。准备切换到该分发方式时，先更新 tag 发布工作流，使 GitHub Releases 不再自动发布 ad hoc 包。本机配置好 Developer ID Application 和公证钥匙串配置后，可以用以下命令准备产物。构建号需要高于上次发布。

```sh
FOLDERIT_BUILD_NUMBER=5 FOLDERIT_NOTARY_PROFILE=folderit scripts/package.sh --universal --github-release
```

存在多个 Developer ID 签名身份时，用 `SIGN_IDENTITY` 指定本产品已使用的身份。脚本签名、公证、装订票据，并用最终 ZIP 的 SHA-256 生成 `release.json`。将 ZIP 和 `release.json` 同时加入 GitHub 上的正式 Release，供 App 通过最新版地址读取。[GitHub Releases 下载链接](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases) · [Apple 公证流程](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)

自有 HTTPS 更新源也可以通过 `FOLDERIT_UPDATE_FEED_URL` 配置。公证并重新归档后，用最终 ZIP 的校验值更新清单，再把两份文件一起发布。Developer ID 公版和 Apple Development 本机版各自沿用兼容的签名身份。

## 产品与测试资料

- [引导与动效](INTERACTION.md) 说明界面行为、减弱动态效果和演示素材的维护方式。
- [PRD](PRD.md) 定义 Finder 自动定位、置顶目录与全局搜索的交互。
- [MVP 范围](P0_NON_GOALS.md) 说明目录钉住、系统最近位置与后续的 Finder 内搜索。
- [验收清单](VERIFICATION_CHECKLIST.md) 列出各类面板和异常场景的检查项。
- 在有图形会话的 Mac 上运行 `FOLDERIT_LIVE_OVERLAY=1 swift test --filter SearchOverlayTests` 可检验原生目录行的图钉与定位按钮。
- [0.3.0 使用体验验收](verification/2026-12-02-product-experience.md) 记录首次运行、动效和宿主面板实测。
- [2026 年 11 月真机记录](verification/2026-11-28-mvp.md) 记录当时测试的宿主、系统版本与结果。
