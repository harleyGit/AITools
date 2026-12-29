# macOS 清理脚本

以下命令从 `Skills/macos-app-uninstaller` 目录运行。脚本使用 macOS 自带的 Bash 3.2 和系统命令。`/bin/bash scripts/<脚本名>` 可以从对应目录单独运行，不依赖网页。每个脚本支持 `--help`。

## 按应用卸载

### `uninstall-macos-app.sh` 永久清理

先用 `--dry-run` 查看应用身份和具体路径。选定应用后，脚本从 `.app/Contents/Info.plist` 读取主 Bundle ID 和关联子 Bundle ID。已卸载应用可以传入核实过的 `--bundle-id`，也可以用已知应用别名。多个候选时，交互终端让你选择一个应用。非交互调用应提供完整 `.app` 路径。

```bash
/bin/bash scripts/uninstall-macos-app.sh --dry-run "Example App"
/bin/bash scripts/uninstall-macos-app.sh --dry-run "/Applications/Example App.app"
/bin/bash scripts/uninstall-macos-app.sh --dry-run --bundle-id com.example.app
```

核对范围后可以去掉 `--dry-run`，在终端输入 `DELETE` 确认。已获明确授权的非交互调用可用 `--yes`。默认包含已识别的设置、数据库、本地备份和缓存，`--purge-data` 与默认范围相同。没有参数时可以在终端输入软件名。待核实和跳过项目会在报告中注明。

Magpie 默认保留 `~/.config/magpie/library`。完整清理前请按官方流程断开已接入的 Agent 并恢复配置。`--cache-only` 与 `--purge-magpie-config` 只接受已卸载的 Magpie 和 `--bundle-id com.yetone.magpie`，二者不能同时使用，也不可与 `--purge-data` 同用。

```bash
/bin/bash scripts/uninstall-macos-app.sh --dry-run --cache-only --bundle-id com.yetone.magpie
/bin/bash scripts/uninstall-macos-app.sh --dry-run --purge-magpie-config --bundle-id com.yetone.magpie
```

### `delete-mac-app.sh` 废纸篓

此独立入口等同于 `uninstall-macos-app.sh --trash`。它承接原 `clear_mac_app/delete-mac-app.sh` 的按名称交互入口。可以传应用名、名称片段或完整 `.app` 路径，也可以不传目标并按提示输入。

```bash
/bin/bash scripts/delete-mac-app.sh --dry-run "Example"
/bin/bash scripts/delete-mac-app.sh --dry-run "/Applications/Example App.app"
/bin/bash scripts/delete-mac-app.sh
```

名称片段只用于查找应用包。选定或定位到确切应用后，脚本按 Bundle ID 和已核实的应用规则列出 `NORMAL` 项目。只有输入 `y` 或 `yes` 才会移动这些项目，默认回车取消。移动到 `~/.Trash` 时，已有同名文件或链接会让新项目依次使用 `.1`、`.2` 等后缀。需要恢复时，从 Finder 的废纸篓把项目移回报告中的原路径。

`SKIPPED`、`跳过` 和 `保留` 路径不会被移动。它们可能是共享容器、符号链接、名称相同而归属未知的数据，或有同一 Bundle ID 的其他安装副本仍在使用的资源。检测到同一 ID 的副本时，只移动选中的应用包。废纸篓模式要求同卷移动，跨卷或无权限的项目会报告失败。`--trash` 需要 `y` 或 `yes`，不能配合 `--yes` 或网页永久清理清单。

### 权限

脚本以当前账户权限运行。永久卸载发现清单中的父目录不可写时，会在删除和停止应用前退出。废纸篓模式会记录单项移动失败，接着处理其他已确认项目。需要管理员权限时，在 Finder 或系统设置中处理具体项目，由 macOS 原生界面验证权限。

## `scan-app-junk.sh` 应用缓存、日志和整理线索

默认只读，扫描当前用户标准目录。`--days N` 仅列出最近 N 天未更新的项目。指定 `--execute` 后，普通缓存及日志需要输入 `DELETE`，已核准的非交互任务可使用 `--yes`。`--select` 可重复提供本次扫描中的精确绝对路径。

```bash
/bin/bash scripts/scan-app-junk.sh
/bin/bash scripts/scan-app-junk.sh --days 30
/bin/bash scripts/scan-app-junk.sh --days 90 --execute --select "$HOME/Library/Caches/com.example.app"
```

下载的安装包、疑似应用残留、重要或大体积缓存分别使用 `--include-downloads`、`--include-data`、`--include-review`。这些类别须提供精确 `--select` 且在交互终端输入 `DELETE`，不能使用 `--yes`。疑似应用残留只表示应用索引没有匹配结果。CocoaPods 缓存按下文的专用脚本按版本清理。

## `scan-large-files.sh` 大文件

按磁盘实际占用报告超过阈值的普通文件，默认阈值 200 MB。`--root` 和 `--exclude` 可重复指定。排除项在遍历时剪枝。扫描不跟随符号链接或跨设备，不删除文件，也不读取文件内容。

```bash
/bin/bash scripts/scan-large-files.sh --exclude "$HOME/Projects"
/bin/bash scripts/scan-large-files.sh --root "$HOME/Downloads" --threshold-mb 50
```

## `scan-large-dirs.sh` 大目录

报告目录累计占用，默认阈值 200 MB。没有显式指定根时，从当前用户的一级目录和常见系统目录开始扫描。`--root` 和 `--exclude` 可重复指定，排除路径必须是扫描根或它的直接子目录。父目录已包含子目录用量，不能把两者相加。此脚本只读。

```bash
/bin/bash scripts/scan-large-dirs.sh --root "$HOME" --exclude "$HOME/Projects"
/bin/bash scripts/scan-large-dirs.sh --root "$HOME/Downloads" --threshold-mb 100
```

## `prune-cocoapods-cache.sh` CocoaPods 版本裁剪

默认预览 `~/Library/Caches/CocoaPods/Pods`，每个 Pod 的 Release 与 External 分别处理。最近 `--days N` 天有改动的版本全部保留，再按时间补足每组 `--keep` 项，默认 15 天和 3 项，`--keep` 可取 2 或 3。External 条目是哈希快照。执行后，较旧工程可能需要重新下载依赖。

```bash
/bin/bash scripts/prune-cocoapods-cache.sh
/bin/bash scripts/prune-cocoapods-cache.sh --days 30 --keep 3 --report "$HOME/Desktop/pods-preview.log"
```

预览会产生报告，默认放在桌面，`--report` 可指定获准写入的绝对路径。实际清理需 `--execute` 并输入 `DELETE`，已核准的非交互执行可用 `--execute --yes`。隔离验证时，`--cache` 可指定包含 Release、External 和 Specs 的独立夹具目录。

## 网页清单约定

`web-cleanup.sh` 是工具箱与终端共用的入口。可在 Skill 目录直接运行以下命令，子命令后的参数转交给相应脚本。`uninstall` 子命令只做预览。

```bash
bash scripts/web-cleanup.sh --help
bash scripts/web-cleanup.sh junk --days 30
bash scripts/web-cleanup.sh files --root "$HOME/Downloads" --threshold-mb 200
bash scripts/web-cleanup.sh folders --root "$HOME/Documents" --threshold-mb 300
bash scripts/web-cleanup.sh uninstall "Visual Studio Code"
bash scripts/web-cleanup.sh pods --keep 3 --days 15
```

网页应先预览，收到用户的 `DELETE` 确认后才能调用执行命令。卸载预览使用 `--dry-run --web-plan PATH`，执行使用 `--yes --web-plan PATH` 复查同一快照。快照前两个空字节字段是 Bundle ID 和应用路径，后续每项为路径及文件指纹。应用清理扫描通过 `HG_WEB_SCAN` 输出空字节分隔的类别、大小、路径及指纹，执行通过 `HG_WEB_PLAN` 核对已选普通项。CocoaPods 使用 `HG_WEB_PLAN` 生成及核对逐行的版本计划。网页清单由本机服务保存在该次操作的私有目录。
