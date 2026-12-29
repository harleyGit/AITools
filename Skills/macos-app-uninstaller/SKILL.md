---
name: macos-app-uninstaller
description: 当用户要求卸载 macOS 应用、查找卸载残留、扫描大文件或目录、清理缓存或按版本裁剪 CocoaPods 缓存时使用。先区分只读扫描和实际删除。
---

# macOS 软件卸载与清理

在本技能目录用 `/bin/bash scripts/<脚本名>` 运行。应用卸载、文件扫描和缓存裁剪各有终端入口。HG 工具箱也调用这些脚本。[命令和参数详解](README.md) · [逐脚本终端示例](scripts/README.md)

## 卸载应用或清理其残留

1. 应用名、路径或身份不明确时先问；多个候选由用户选择。用 `/bin/bash scripts/uninstall-macos-app.sh --dry-run "<软件名或 .app 路径>"` 核对清单。`.app` 已删除时，用 `--dry-run magpie` 等已核实的内置名称，或 `--dry-run --bundle-id <已核实的 ID>` 查残留。
2. 以实际 `Contents/Info.plist` 的主/辅助 Bundle ID 和准确路径判断归属。应用可以用短名将数据单独写在 `~/.config`、`~/.cache` 等位置；非标准目录只用精确 ID 或有官方依据的应用专属规则。脚本对未知应用只把默认 XDG 目录中的精确同名项标成 `[待核实]`。不按关键词、ID 前缀或普通同名目录删除，跳过符号链接；不执行未知的第三方卸载脚本。
3. **永久清理会跳过废纸篓**。默认范围包括应用专属设置、数据库、本地备份和缓存，`--purge-data` 与默认行为相同。核对清单并确认用户授权后，去掉 `--dry-run`，在终端输入 `DELETE`。仅已明确授权的非交互任务可传 `--yes`。如果只想移除 `.app` 并保留数据，请使用 Finder。目标父目录不可写时，脚本会停止并列出路径。需要授权时请通过 Finder 或系统设置处理。
4. 按默认范围完整清理 Magpie 前，确认接入的 Agent 已按[官方流程](https://usemagpie.ai/docs/zh/start#uninstall)断开并恢复配置。只清缓存用 `--dry-run --cache-only --bundle-id com.yetone.magpie`。`~/.config/magpie/library` 默认保留；若用户明确授权连资源库和备份一起删除，仅用 `--dry-run --purge-magpie-config --bundle-id com.yetone.magpie` 核对已卸载 Magpie 的整个 `~/.config/magpie`，并说明引用资源库的链接会失效，其他 Agent 配置不会被恢复。CC Switch 的完整清理包含整个 `~/.cc-switch`。两者管理的其他工具配置均不由脚本删除；共享容器、钥匙串、云端数据、系统历史、独立备份及未核实的自定义目录不在默认清理范围内；普通文稿和用户目录不得当作残留。
5. 删除后按预览范围复核，分别报告已删除、失败、保留和重建项。估算占用不等于实际释放，未发现范围内残留不等于全盘无痕。

## 移到废纸篓

旧 `clear_mac_app` 的可恢复卸载已合入。用 `bash scripts/delete-mac-app.sh --dry-run "Visual Studio Code"` 核对清单。需要执行时去掉 `--dry-run`，逐项核对后由用户在终端输入 `y` 或 `yes`。同一能力可用 `bash scripts/uninstall-macos-app.sh --trash "Visual Studio Code"` 调用。

## 磁盘空间：先选只读扫描

| 目标 | 脚本与边界 |
| --- | --- |
| 应用缓存、日志、安装包和疑似残留 | `scripts/scan-app-junk.sh`。默认全部时间；`--days N` 只看最近 N 天未更新的候选，仅扫描当前用户的标准位置。 |
| 大文件 | `scripts/scan-large-files.sh`。默认 200 MB 阈值，扫描可访问的普通文件；用 `--exclude` 在遍历前跳过指定子树。 |
| 大目录累计占用 | `scripts/scan-large-dirs.sh`。默认检查主目录的一级目录及常见系统根目录；`--exclude` 仅支持对应扫描根或直接子目录，不以事后隐藏代替排除。父子目录以及文件/目录报告的占用不能相加。 |

大文件和大目录扫描不删除、不读文件内容、不跨外接或网络卷；权限受限的路径不保证覆盖。三个扫描器只输出到终端，不自动写桌面日志。隔离验证大文件/大目录扫描可用 `--root <测试目录> --threshold-mb N`。

- 普通缓存/日志先看预览及范围，再授权 `--execute`；不带 `--days` 会涵盖仍使用的普通候选。交互输入 `DELETE`；非交互 `--yes` 仅用于已核准的普通缓存/日志。
- 安装包、未匹配应用索引的数据、重要诊断及大缓存（单项至少 256 MB，或重要构建/迁移/系统服务缓存）不自动删除。核实来源和用途后用对应 `--include-downloads`、`--include-data` 或 `--include-review` 配合精确 `--select`，且在交互终端确认；不可用 `--yes`。按大小或日期不能断定应用升级缓存、离线依赖或工作目录可以删除。
- 回收站安装包只能按已核实的单项路径、文件类型及状态处理，不清空整个回收站。若 `go env GOCACHE` 精确指向 `~/Library/Caches/go-build`、无运行中的 Go 构建且用户授权，可用 `go clean -cache`，不可用 `go clean -modcache`；之后需重新编译并复查实际空间。

## CocoaPods 缓存裁剪

按版本清理 `~/Library/Caches/CocoaPods` 时只用 `scripts/prune-cocoapods-cache.sh`，不要走整目录清理。预览先于 `--execute`；仅已核对且明确授权时可用 `--execute --yes`。每个 Pod 的 Release 与 External 分组独立，保留最近 15 天有改动的条目且每组至少保留最近 3 项；External 是哈希快照，不是语义版本。具体保留规则见 [README](README.md#cocoapods-缓存按版本裁剪单独脚本)。

预览也会写日志，默认在桌面；不希望写桌面时只可用获准的新绝对路径 `--report <路径>`，不允许写日志则不执行。报告日志、实际删除与失败、估算和可用空间变化；提醒旧工程可能需要重新下载依赖。隔离测试的清理结果不代表真实 Mac 已清理。
