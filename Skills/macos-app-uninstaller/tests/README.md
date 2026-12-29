# macOS 卸载与磁盘清理回归测试

在 macOS 上以普通用户用 Bash 3.2 或更新版本运行。在 `macos-app-uninstaller` 目录下，任选一条命令即可单独执行对应测试，无需传参。

| 覆盖行为 | 从技能目录运行 |
| --- | --- |
| 应用卸载、残留复查、符号链接、废纸篓确认及重名保护 | `bash tests/test-uninstall-macos-app.sh` |
| 应用垃圾扫描、按天筛选、选择性删除与人工核实 | `bash tests/test-scan-app-junk.sh </dev/null` |
| 大文件大小、分类、排除项与扫描根校验 | `bash tests/test-scan-large-files.sh` |
| 文件夹累计占用、子树排除与扫描根校验 | `bash tests/test-scan-large-dirs.sh` |
| CocoaPods 缓存保留策略、配套 podspec 和删除结果 | `bash tests/test-prune-cocoapods-cache.sh` |

例如，从 `tests` 目录可运行 `bash test-scan-large-files.sh`。测试会按自身路径定位同一技能目录下 `scripts` 中的脚本。每次运行都会创建独立的样本目录，包括模拟应用、主目录或缓存。删除用例只处理这些样本，测试退出时会回收自己的样本目录。应用垃圾测试使用 `</dev/null` 提供非交互输入，这样即可验证无人值守清理的拒绝场景。

通过时终端会显示 `PASS:` 并返回状态 `0`。若返回非零状态，可在命令中用 `bash -x` 代替 `bash`，查看失败前执行的语句。
