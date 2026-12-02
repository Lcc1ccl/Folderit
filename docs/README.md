# 开发与验证

安装和基础用法见[项目首页](../README.md)。应用使用 Swift 6、AppKit 和 SwiftUI，部署目标为 macOS 14。

## 在本机运行

```sh
swift test
scripts/package.sh
open dist/Folderit.app
```

主程序常驻菜单栏。双击应用后，从菜单栏的「使用指南…」可再次打开引导。「设置…」显示权限状态，在系统设置改动后可手动重新检查。

| 遇到的情况 | 操作 |
|---|---|
| 系统设置里找不到 Folderit | 前往系统设置的隐私设置，进入辅助功能权限列表，点加号，选择刚刚运行的 Folderit.app。引导中的授权帮助可在 Finder 中显示这份应用。 |
| 想使用 Finder 目录 | 从引导请求「Finder 自动化」。若曾拒绝，前往隐私设置的「自动化」，在 Folderit 下启用 Finder。 |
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

### 公开分发

本仓库的默认命令生成本机构建。准备公开下载包时，将 `SIGN_IDENTITY` 设为发布者自己的 Developer ID Application 签名身份，运行上面的双架构归档命令。脚本启用 Hardened Runtime 并声明 Finder 自动化所需的 Apple Events entitlement。

使用 Apple 的 `notarytool` 提交已签名的 ZIP。公证获准后，向应用包装订票据并验证，重新压缩装订后的应用，再生成最终下载文件的校验值。Apple 提供[公证流程与命令示例](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)。

## 产品与测试资料

- [引导与动效](INTERACTION.md) 说明界面行为、减弱动态效果和演示素材的维护方式。
- [PRD](PRD.md) 定义 Finder 自动定位、置顶目录与全局搜索的交互。
- [MVP 范围](P0_NON_GOALS.md) 说明目录钉住、系统最近位置与后续的 Finder 内搜索。
- [验收清单](VERIFICATION_CHECKLIST.md) 列出各类面板和异常场景的检查项。
- 在有图形会话的 Mac 上运行 `FOLDERIT_LIVE_OVERLAY=1 swift test --filter SearchOverlayTests` 可检验原生目录行的图钉与定位按钮。
- [0.3.0 使用体验验收](verification/2026-12-02-product-experience.md) 记录首次运行、动效和宿主面板实测。
- [2026 年 11 月真机记录](verification/2026-11-28-mvp.md) 记录当时测试的宿主、系统版本与结果。
- [已知问题](KNOWN_ISSUES.md) 与[旧版技术设计](folderit_技术设计文档（codex交付版）.md) 保留实现沿革。
