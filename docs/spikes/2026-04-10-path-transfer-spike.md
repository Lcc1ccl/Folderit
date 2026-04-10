# Path Transfer Spike

Date: 2026-04-10

## Goal

验证“从 overlay 选中目录 → 当前 dialog 跳转到目标路径”这条链路是否可落地。

## Strategy chosen

选择保守 fallback：

1. 发送 `⌘⇧G`
2. 输入目标路径
3. Return
4. Return

## What landed

- `PathTransferService`
- `CGEventPathTransferEventSender`
- `FileSystemPathValidator`
- `TaskPathTransferSleeper`
- `ApplySelectedPathUseCase`

## Verified automatically

已用测试锁定：

- 缺失路径先失败，不发送输入
- 正常路径的事件顺序正确
- apply success 后写入 Recents
- apply failure 时不写 Recents

## Runtime caveat

这条路径当前只声明支持标准系统 dialog。

对非标准 picker：

- 可能检测不到
- 或无法完成 `Go to Folder` fallback
