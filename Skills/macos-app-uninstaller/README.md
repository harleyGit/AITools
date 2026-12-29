# macOS 通用软件卸载器

根据实际应用包或已核实的 Bundle ID 卸载应用。**默认完整清理已识别的应用专属数据**：设置、数据库、应用自身的备份、缓存和日志都会永久删除，不经过废纸篓。`.app` 已被 Homebrew 等工具卸载后，也可以单独清理残留。

拖走 `.app` 只移除了应用包。应用可另在 `~/Library` 保存日志或偏好，也可能按短名在 `~/.config`、`~/.cache` 等目录保存数据；重新安装时通常可以继续使用这些数据。例如，Magpie 官方安装脚本的 `--uninstall` 默认就保留 `~/.config/magpie`。旧版通用卸载规则只在这些隐藏目录查精确 Bundle ID，因此 `com.yetone.magpie` 匹配不到短名 `magpie`。

## 预览、卸载与复查

以下命令从 `macos-app-uninstaller` 技能目录运行，直接交给 `/bin/bash`，无需更改脚本执行位。卸载与磁盘清理的执行边界见 [SKILL.md](SKILL.md)。

```bash
# 先预览将永久删除的路径
/bin/bash scripts/uninstall-macos-app.sh --dry-run "cc-switch"

# 仅确认永久清理清单中的数据、并备份仍需要的数据后执行
/bin/bash scripts/uninstall-macos-app.sh "cc-switch"

# 如需再次手动核对
/bin/bash scripts/uninstall-macos-app.sh --dry-run "cc-switch"
```

也可以传入软件名或应用路径；不传名称时会提示输入：

```bash
/bin/bash scripts/uninstall-macos-app.sh --dry-run "/Applications/Firefox.app"
/bin/bash scripts/uninstall-macos-app.sh "/Applications/Firefox.app"
/bin/bash scripts/uninstall-macos-app.sh --dry-run
```

`--dry-run` 不修改文件。执行永久清理时需在终端输入 `DELETE`。已明确授权的非交互调用使用 `--yes`。`[用户]`、`[系统]` 是清理目标；`[保留]` 是特意保留的数据，`[待核实]` 仅供排查、不会删除。旧命令中的 `--purge-data` 仍可用，效果与默认相同。实际删除后会按同一规则复查；存在已识别但未删除的目标（例如权限不足、符号链接或后台进程重新写入）时会列出路径并返回非零状态。

## 移到废纸篓

原 `clear_mac_app` 的入口已合入。`delete-mac-app.sh` 会调用同一套应用与残留识别规则，并提供移到废纸篓的操作。以下示例在本 Skill 目录运行。

```bash
/bin/bash scripts/delete-mac-app.sh --dry-run "Visual Studio Code"
/bin/bash scripts/delete-mac-app.sh "Visual Studio Code"
```

实际移动前需要在终端输入 `y` 或 `yes`。有多个候选时，先选定一个应用或使用其完整 `.app` 路径。也可以给 `uninstall-macos-app.sh` 传入 `--trash`。如果要从废纸篓取回文件，请根据输出所列的原路径放回对应位置。所有脚本的终端示例见 [脚本手册](scripts/README.md)，自动化验证见 [回归测试](tests/README.md)。

## 已用 Homebrew 卸载，单独清理残留

Finder 或官方工具已移除 `.app` 时，同样可以先预览残留：

```bash
# Magpie：应用已移除时按名称或已核实的 Bundle ID 预览
/bin/bash scripts/uninstall-macos-app.sh --dry-run magpie
/bin/bash scripts/uninstall-macos-app.sh --dry-run --bundle-id com.yetone.magpie

# CC Switch：默认删除整个 ~/.cc-switch 及已识别的 Library 残留
/bin/bash scripts/uninstall-macos-app.sh --dry-run "cc-switch"
/bin/bash scripts/uninstall-macos-app.sh "cc-switch"

# 其他已卸载的软件：用已核实的 Bundle ID 同样执行完整清理
/bin/bash scripts/uninstall-macos-app.sh --dry-run --bundle-id com.example.app
/bin/bash scripts/uninstall-macos-app.sh --bundle-id com.example.app
```

`com.example.app` 是占位示例。对未内置规则的应用，建议直接用此脚本卸载：有 `.app` 时可以读取应用名称和辅助组件 ID。若先用 Homebrew 卸载，请先从预览记下 Bundle ID；只传 ID 时不会推测原应用名称或子组件。

脚本运行时无需 Homebrew 或联网，也不会调用 `brew uninstall --zap`。如果标准应用目录中还有匹配的 `.app`，按名称运行会卸载它；`--bundle-id` 会拒绝仍能找到应用的情况。需要注销 Homebrew 的安装记录时，先用 Homebrew 卸载应用，再用脚本清理剩余数据。

### 已核实的应用专属路径

| 应用 | 额外清理路径 | 保留 |
| --- | --- | --- |
| [Magpie](https://usemagpie.ai/docs/zh/start#uninstall)（`magpie`，`com.yetone.magpie`） | `~/.config/magpie` 中的设置、供应商数据、用量和本地备份等，`~/.cache/magpie`、`~/Library/Caches/magpie`、`~/Library/Logs/magpie`、`~/Library/LaunchAgents/com.yetone.magpie.serve.plist` | 默认保留 `~/.config/magpie/library`，也不改动已接入 Agent 的配置 |
| [CC Switch](https://formulae.brew.sh/cask/cc-switch)（`cc-switch`、`CC Switch`、`ccswitch`） | 整个 `~/.cc-switch`，含供应商设置、数据库、技能和备份 | `~/.codex`、`~/.claude`、`~/.gemini` 等其他工具配置 |
| [Visual Studio Code 正式版](https://code.visualstudio.com/docs/setup/uninstall#_clean-uninstall)（`visual-studio-code`、`Visual Studio Code`、`VS Code`） | `~/.vscode`、`~/Library/Application Support/Code` | `~/.vscode-shared`、Insiders 数据、项目目录内的 `.vscode` |

Magpie 的 [数据目录](https://github.com/yetone/magpie/blob/v0.1.7208/internal/appdir/appdir.go)和[后台服务](https://github.com/yetone/magpie/blob/v0.1.7208/internal/daemon/launchd.go)均有官方定义。若曾通过 Magpie 接入 Codex、Claude Code 或 OpenCode，按默认范围清理之前请先按官方流程断开 Agent、恢复其配置；直接删应用文件不会还原这些改动。资源库内的技能、MCP 服务和钩子可能正在被引用，默认清理会保留资源库，只有配置根变为空目录时才移除它。

如果 Magpie 已卸载、Agent 尚未断开，可以先预览仅缓存模式：

```bash
/bin/bash scripts/uninstall-macos-app.sh --dry-run --cache-only --bundle-id com.yetone.magpie
```

核对清单后去掉 `--dry-run` 即可清理。此模式只检查 `~/.cache` 和 `~/Library/Caches` 下以 `magpie` 或 `com.yetone.magpie` 精确命名的项目；设置、备份、资源库、日志和启动项保留。`--cache-only` 仅用于已卸载 Magpie 的上述 Bundle ID，不能与 `--purge-data` 同用。

如果明确要永久删除整个 `~/.config/magpie`，包括 `library` 和本地备份，请先预览：

```bash
/bin/bash scripts/uninstall-macos-app.sh --dry-run --purge-magpie-config --bundle-id com.yetone.magpie
```

该模式只处理已卸载 Magpie 的这一个默认配置目录，不跟随符号链接。删除后，指向资源库的外部链接会失效，Agent 和 Homebrew 的外部配置或记录会原样保留。此选项不能与 `--cache-only` 或 `--purge-data` 同用。

曾设置 `XDG_CONFIG_HOME` 或 `XDG_CACHE_HOME`、迁移数据目录、使用便携模式或额外安装命令行时，还需核对自定义位置、链接目标、应用旁的 `data` 和安装器管理的命令（例如 `~/.local/bin/magpie`）。请按原安装方式或应用设置核对这些路径，脚本不自动清理。

## 权限提示

永久清理前会检查目标父目录的写入权限。发现不可写目录时，脚本会在停止进程或删除项目之前退出，并列出需要处理的路径。请在 Finder 或系统设置中使用 macOS 的原生授权处理该项目，再重新预览。废纸篓模式会列出移动失败的项目并继续处理其他已确认项目。

## 清理范围

- 应用 `.app`
- `Application Support` 中确认为该应用的数据，含其中的数据库、设置和本地备份
- `Caches`
- `Preferences`
- `HTTPStorages`、`WebKit`
- `Saved Application State`
- 沙盒 `Containers`、`Application Scripts`
- 应用包内同一 Bundle ID 命名空间下的辅助程序数据
- Cookies、ByHost 偏好和诊断报告
- 日志和崩溃报告
- 用户及系统 LaunchAgent/LaunchDaemon
- PrivilegedHelperTools 中与 Bundle ID 明确关联的辅助程序
- 主目录里以 Bundle ID 精确命名的 `~/.<Bundle ID>`、`~/.config/<Bundle ID>`、`~/.cache/<Bundle ID>`、`~/.local/share/<Bundle ID>`、`~/.local/state/<Bundle ID>`（不从 `com.apple.*` 系统 ID 推导）

对于未内置专属规则且仍有 `.app` 的应用，也会检查默认 XDG 目录 `~/.config`、`~/.cache`、`~/.local/share` 和 `~/.local/state` 中与应用名称精确相同的目录。这些路径只会列为 `[待核实]`，不会加入删除清单。

清理范围限于当前用户、标准系统目录及已核实的应用专属路径，不追踪符号链接指向的数据，不按关键词猜测隐藏目录。自定义位置、共享容器、钥匙串、云端同步、Time Machine 或系统历史记录不在范围内，因此不能保证整台 Mac 如同从未安装过。普通文稿、下载文件及其他软件数据不属于卸载目标。

回归测试仅操作新建的临时目录：

```bash
/bin/bash tests/test-uninstall-macos-app.sh
```

## 磁盘扫描与残留清理（独立 Shell 脚本）

脚本是 `scripts/scan-app-junk.sh`，使用 macOS 自带 `/bin/bash` 3.2、`find`、`stat`、`du` 和 `PlistBuddy`，**不需要 Python、Homebrew 或管理员权限**。默认只读；任何清理都必须明确加上 `--execute`。

### 非 App 专项：扫描本机超过 200 MB 的单个文件

```bash
bash scripts/scan-large-files.sh

# 排除用户指定文件夹及内部所有文件，必须在遍历前排除
bash scripts/scan-large-files.sh --exclude "$HOME/HGFiles"
```

只读扫描当前用户及常见系统目录中可访问的文件，按实际磁盘占用列终端表格，显示路径与保留原因；大于等于 1 GB 使用 GB、3 位小数。不跨挂载点、不跟随符号链接，不读取文件内容，也不写桌面日志。为防 APFS firmlink 重新进入被排除目录，不遍历 `/System/Volumes`；其他账户、系统保护的路径和外接/网络卷未覆盖。**不是删除命令**：普通文档、项目产物、安装包、系统文件及应用数据不能仅凭大小批量清除。目录的累计占用另看 `scan-large-dirs.sh`；`scan-app-junk.sh` 中“待核实应用数据”仅表示未匹配应用索引，**不是已卸载的证明**。必须核实来源和是否被仍安装的应用使用后，才能逐项交互确认清理。

测试时可用 `--root /完整目录 --threshold-mb 1` 限定扫描范围；不要用测试目录的结果冒充整机结果。

### 文件夹累计占用（不仅是单文件）

```bash
# 扫描当前用户主目录其余一级子目录及本机常见系统目录；
# 从遍历前排除整个 HGFiles 子树（包括里面的代码和文档）
bash scripts/scan-large-dirs.sh --exclude "$HOME/HGFiles"
```

按目录实际占用筛选超过 200 MB 的文件夹，并打印终端表格；不读取文件内容，不删除、不生成桌面日志。父子文件夹均可能列出，大小**相互重叠，不能求和**。`--exclude` 只支持扫描根目录本身或其**直接**子目录，拒绝无法安全跳过的更深路径；`--root /目录 --threshold-mb 1` 可对隔离夹具测试。为避免 APFS firmlink 绕过排除项，不扫描 `/System/Volumes`，只扫描 `/System/Library` 和 `/System/Applications`；仅覆盖当前用户可访问的目录、本机内置卷，受权限保护及外接/网络卷不保证覆盖。不要把目录表与单文件表相加计算可释放空间。

### 1. 只读扫描

```bash
# 不指定时间：扫描全部符合目录规则的候选，不删除
/bin/bash scripts/scan-app-junk.sh

# 指定时间：仅列出整个目标最近 30 天都未更新的项目
/bin/bash scripts/scan-app-junk.sh --days 30

# 只看 90 天以上未更新的项目，并保存完整报告
/bin/bash scripts/scan-app-junk.sh --days 90 > "$HOME/Desktop/app-junk-report.txt"

# 查看参数帮助
/bin/bash scripts/scan-app-junk.sh --help
```

**不带 `--days` = 全部时间**，不是默认 30 天；带 `--days N` 只列出最近 N 天没有更新的候选。报告逐项显示类别、路径和 `du` 估算占用（MB；不小于 1 GB 时以三位小数显示 GB），并汇总候选大小。占用不等于一定能释放的空间。

### 2. 清理缓存和日志

```bash
# 清理 90 天以上未更新的用户缓存/日志
/bin/bash scripts/scan-app-junk.sh --days 90 --execute

# 不限时间：清理扫描到的全部候选缓存/日志，包含仍在使用的应用缓存
/bin/bash scripts/scan-app-junk.sh --execute

# 只清理扫描清单中的一个缓存目录
/bin/bash scripts/scan-app-junk.sh --execute --select "$HOME/Library/Caches/com.example.app"
```

交互终端中需输入 `DELETE` 确认；对于经你核准的普通缓存/日志，非交互环境可在上述清理命令中加 `--yes`。**务必先只读查看清单**：普通缓存即使目前在使用，也可能被删除并重新生成。CocoaPods/Yarn/Homebrew 等开发依赖缓存、系统服务缓存、应用迁移缓存、诊断报告及单项不小于 256 MB 的缓存被标为“重要或大体积缓存/诊断”，**不会被普通 `--execute` 自动删除**；下载的安装包、应用副本及未匹配应用索引的待核实数据也不会自动删除。

脚本打印每个已删除路径及大小，并输出按 `du` 估算的 **MB 或 GB** 总量和执行前后 `df` 显示的可用空间变化。两者可能不同：APFS 快照、硬链接/克隆、正在写入的文件或应用立即重新生成缓存都会影响实际值。失败或未删除的路径不计入“已删除”。

实际输出示例（2026-11-23 的一次运行）：

```text
已删除：19228 KB | /Users/huanggang/Library/Caches/.lingma
...
完成：删除 32 项，失败或跳过 0 项；按目标文件估算释放 34.3 MB (0.03 GB)。
磁盘可用空间变化：+29.9 MB (+0.03 GB)；APFS 快照、缓存重建等可能影响此数值。
```

这次的**完整删除路径、全部未删除路径、大小及具体风险**记录在 `reports/cleanup-2026-11-23.md`；清理后需要继续检查时，重新运行不带 `--execute` 的扫描命令。注意已运行的应用可能立即重建少量缓存或日志。

### 3. 单独清理下载的安装包或应用副本

```bash
/bin/bash scripts/scan-app-junk.sh --execute --include-downloads \
  --select "$HOME/Downloads/Example-Installer.dmg"
```

支持 `~/Downloads` 顶层的 `.dmg`、`.pkg`、`.mpkg`、`.app.zip`、`.app`，只有被扫描列出的精确完整路径才能选择。`.app` 可能是唯一运行中的应用，不要仅凭“它在下载目录”就删除。**必须在交互终端输入 `DELETE`；`--yes` 对此类别无效。**

### 4. 核实后单独清理疑似卸载残留

```bash
/bin/bash scripts/scan-app-junk.sh --execute --include-data \
  --select "$HOME/Library/Application Support/com.example.removed"
```

只报告 `~/Library/Application Support`、`~/Library/Containers`、`~/Library/HTTPStorages` 顶层 Bundle ID 形状的目录/文件。如果未匹配到扫描到的应用 Bundle ID，它**只是疑似**残留：软件可能装在其他位置、使用另一 Bundle ID，或者数据由其他仍在运行的软件共用。先核实来源，再在交互终端逐项输入 `DELETE`；不支持批量清理或 `--yes`。

### 5. 按路径清理“重要或大体积缓存/诊断”

```bash
# 示例：仅在退出 Trae 并核实缓存可重新获取后，单独清理其缓存
/bin/bash scripts/scan-app-junk.sh --execute --include-review \
  --select "$HOME/Library/Caches/Trae"

# 示例：只清理一个经核实不再需要的旧诊断报告目录
/bin/bash scripts/scan-app-junk.sh --execute --include-review \
  --select "$HOME/Library/Logs/DiagnosticReports"
```

务必先核实具体目录是否有离线依赖、软件迁移数据、故障诊断日志或重新下载成本。只有目录仍出现在当前扫描结果中，才能通过 `--select` 选中；在交互终端输入 `DELETE` 确认，不能加 `--yes`。普通缓存如只想清理单项，则直接 `--execute --select '完整路径'`。

**CocoaPods 是特例**：不要用通用扫描器对 `~/Library/Caches/CocoaPods` 整目录清理；请使用下方的 CocoaPods 专用版本裁剪脚本。

### 扫描范围、安全限制和验证

- 应用索引来自 `/Applications`、`~/Applications`、`/System/Applications`、`~/Downloads` 中的 `.app/Contents/Info.plist`，并读取应用包内辅助组件的 `Info.plist`；匹配不到只表示无法确认归属，不证明已经卸载。
- 缓存与日志只扫描当前用户 `~/Library/Caches` 和 `~/Library/Logs` 的**顶层项目**；不会清理 `com.apple.*`、`org.freedesktop.*` 项。其他系统服务缓存、重要开发缓存及大体积缓存仍会列出供核实，但默认不删。
- 不扫描其他账号、整块磁盘、`/Library` 系统目录、用户文稿、项目代码或主目录中的隐藏文件；因此不能保证找出所有残留。
- 跳过符号链接。删除前复查路径是否仍在限定目录、是否变更；权限不足时跳过并报告失败，不自动提权。
- 可以连续使用多个 `--select`；选中安装包或应用数据时仍需对应的 `--include-downloads` / `--include-data`，且必须人工确认。
- 查看退出状态、删除/跳过计数并再次执行只读扫描，以核对实际清理结果。

在本机临时目录测试扫描器的扫描、限时筛选、实际删除和敏感数据保护（测试只操作新建临时文件）：

```bash
bash tests/test-scan-app-junk.sh
```

## CocoaPods 缓存按版本裁剪（单独脚本）

`~/Library/Caches/CocoaPods/Pods` 可能有大量项目依赖缓存。**不要**使用通用扫描器的 `--include-review --select "$HOME/Library/Caches/CocoaPods"` 整目录清除；改用 `scripts/prune-cocoapods-cache.sh` 保留近期缓存。脚本只需要 macOS 自带的 Bash/`find`/`stat`/`du`/`sort`/`awk`，不需要 Python 或 CocoaPods CLI。

实际目录：`Pods/Release/<Pod>/<版本-校验后缀>` 与 `Pods/External/<Pod>/<哈希快照>`。External 的目录名是来源/哈希缓存键，**不是可靠的语义版本号**；脚本仍按每个 Pod 分组保留最新快照。`Pods/Specs/<Release|External>/<Pod>/<同名条目>.podspec.json` 只有当对应缓存目录被成功删除且 podspec 本身也非近期文件时才会删除；不修改 `Pods/VERSION` 或其他内容。

**保留规则，按优先级执行：**

1. 对每个 Pod 的 `Release` 和 `External` 分别处理；最近 **15 天**内目录**或其内部任何文件**有改动，或者对应 podspec 最近改动，整项保留。
2. 按缓存目录修改时间从新到旧排序，从其余旧项目中补足到每组**至少 3 项**（可用 `--keep 2` 指定至少 2 项）。
3. 如果近期缓存已有 4 项，即使超过 3 项也全部保留；如果一组不足 3 项则全部保留。
4. 只有其余过旧条目列为删除候选；执行时还会检查路径、改动时间及最近 15 天的文件，变更的项目跳过。

例如：某 Pod 有 5 个缓存，其中 1 项在 15 天内有改动，则保留该项和按修改时间排序较新的另外 2 项，删除最旧的 2 项。

### 预览、执行与桌面日志

```bash
# 只读预览：默认保留最近 15 天及每组至少 3 项
/bin/bash scripts/prune-cocoapods-cache.sh

# 确认预览后执行；终端要求输入 DELETE
/bin/bash scripts/prune-cocoapods-cache.sh --execute

# 无交互终端，已检查预览且明确授权后执行
/bin/bash scripts/prune-cocoapods-cache.sh --execute --yes

# 自定义保留数与近期时长：最近 20 天全部保留，每组至少 2 项
/bin/bash scripts/prune-cocoapods-cache.sh --days 20 --keep 2
/bin/bash scripts/prune-cocoapods-cache.sh --days 20 --keep 2 --execute

# 指定日志完整路径（默认自动生成到 ~/Desktop）
/bin/bash scripts/prune-cocoapods-cache.sh --report "$HOME/Desktop/my-cocoapods-preview.log"
```

**每次运行（包括只读预览）都会生成桌面日志**：`~/Desktop/cocoapods-cache-年月日-时分秒.随机字符.log`。日志包含每条保留/计划删除/实际删除的路径、Pod 分组、大小、原因，以及汇总 MB/GB、`du` 目录缩减量和 `df` 磁盘可用空间变化。报告可能有几千行，可按关键词搜索 `计划汇总`、`执行汇总`、`跳过`。也可用 `--report` 指定路径；此选项会覆盖同名已有文件，请用新文件名。

删除这些缓存后，以前的项目可能需要联网重新下载旧版 Pod 或外部 Git 依赖；如果依赖仓库已下线，旧工程的离线编译可能失败。**先预览、确认旧工程可接受此风险**。脚本不更改项目里的 `Podfile`、`Podfile.lock`、`Pods/` 或源码，只处理当前用户 CocoaPods 的缓存目录。

测试（仅使用新建的临时目录，真实执行测试数据的删除）：

```bash
bash tests/test-prune-cocoapods-cache.sh
```
