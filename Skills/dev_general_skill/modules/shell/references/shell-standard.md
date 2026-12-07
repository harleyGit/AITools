# Shell 标准

- 使用 `kebab-case.sh`、UTF-8、LF、4 空格缩进、`snake_case` 函数及局部变量、`UPPER_SNAKE_CASE` 全局常量；临时文件用 `mktemp`，仅清理本次拥有的资源并用 `trap` 保证异常收尾。
- 首行默认 `#!/usr/bin/env bash`；简单脚本可用 `#!/bin/sh` 或 `#!/usr/bin/env sh`，明确针对 Zsh 时才用 `#!/bin/zsh` 或 `#!/usr/bin/env zsh`，并说明理由和工具要求。
- 默认只使用 Bash 3.2 内建能力和可移植命令参数，避免 GNU 专属选项、关联数组和 nameref；引用变量默认加双引号，显式处理关键命令失败，不用 `eval`、动态命令名或计算的 `-c` 绕过可审查性。
- 使用 `bash -n`（POSIX 使用 `sh -n`）、ShellCheck 和 `shfmt -i 4 -ci`。Zsh 使用自身语法工具，当前框架仍缺相应 AST 检查，须如实报告阻塞。不得从管道、Here Document 或环境拆分参数向解释器输入未经单独检查的代码。静态工具不替代代表性平台验收。
- `grep`、`awk`、`sed`、`jq`、`yq` 或既有 `go test`、`npm test`、`xcodebuild` 可按需要调用。禁止 Python/Ruby/Perl/Node/Deno 等通用解释器执行 Skill 自动化，禁止以 `uv run`、`npx` 等间接包装执行；禁止把脚本伪装成资源文件。调用外部工具的内置业务行为仍须确认范围。
