# FolderSwing Manual Regression Checklist

Date: __________
Machine: __________
macOS: __________
Build: __________

## A. Startup

- [ ] `swift run FolderSwingApp` 可以启动
- [ ] 菜单栏图标出现
- [ ] 菜单中能看到权限状态 / dialog 状态 / recommendation count
- [ ] `Refresh Permissions` 可点击
- [ ] `Permission Guide` 可点击

## B. Permissions

- [ ] Accessibility 未授权时，App 给出明确引导
- [ ] Finder Automation 未授权时，App 进入 reduced mode
- [ ] 授权后点击 `Refresh Permissions`，状态更新正确

## C. Dialog detection

对每个 App 分别验证：

### Safari
- [ ] Open dialog detected
- [ ] Save dialog detected（如适用）

### Chrome
- [ ] Open dialog detected
- [ ] Save dialog detected（如适用）

### Notes
- [ ] Open / export style dialog detected（如适用）

### TextEdit
- [ ] Open dialog detected
- [ ] Save dialog detected

### Obsidian
- [ ] Open / save style dialog detected（如适用）

## D. Overlay behavior

- [ ] overlay 出现在 dialog 下方或空间不足时翻到上方
- [ ] overlay 不抢主焦点
- [ ] dialog 移动时 overlay 跟随
- [ ] dialog 关闭时 overlay 消失
- [ ] 无推荐项时 empty state 合理

## E. Finder Context

- [ ] Finder 前台目录能被读取
- [ ] Finder 当前目录显示为默认推荐项
- [ ] 相同 path 不重复显示

## F. Path apply

至少验证以下三类：

- [ ] Open panel
- [ ] Save panel
- [ ] Choose directory panel

每类都检查：

- [ ] 点击推荐项后目录成功切换
- [ ] 失败时 overlay 保持可见并显示非阻塞错误
- [ ] 成功后 overlay 隐藏
- [ ] 成功后 Recents 更新

## G. Favorites / Recents

- [ ] 点击星标可保存 Favorites
- [ ] 再次点击可取消 Favorites
- [ ] Favorites 会在后续 dialog 中出现
- [ ] Recents 顺序符合最近成功使用结果

## H. Failure cases

- [ ] Finder Automation 缺失时，overlay 仍显示 Favorites / Recents
- [ ] 无效路径不会触发崩溃
- [ ] dialog 关闭后不会残留 overlay
- [ ] App 长时间空闲 CPU 不异常
