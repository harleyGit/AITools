# 回归检查

运行 `bash tests/run-tests.sh`，需要[校验契约](../contracts/validation-contract.md)列出的工具。测试创建独立临时目录；`fixtures/` 的脚本文本不是可执行文件，负例只交给静态解析器。

- 快照取原回复字符、标题顺序和 Git 映射（TC-001～003）。
- 校验器在正负样例验证依赖、语言、注释映射、语法、版本、强制规则、按需加载和演进门禁（TC-004～015、TC-018～019）。
- 分别在 macOS Bash 3.2 和 Linux Bash 运行同一个入口（TC-016～017），再对消费者包运行 `validate-all.sh --strict`。不要按平台跳过失败用例。
- Codex 与 OpenCode 的真实入口和全局规则机制见[平台接入说明](../references/module-usage.md)（TC-020）。命令行成功发现入口不代表模型完成了一次符合规范的任务。

机器只核对注释结构，与代码逐行对照的语义复核是独立门禁。Shell、格式、依赖、宿主结果各自记录，不互相替代。
