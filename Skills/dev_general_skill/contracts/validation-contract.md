# 校验契约 1.0.0

```bash
bash scripts/validate-all.sh --target <目录> [--format text|json] [--strict]
bash scripts/validate-dependencies.sh --target <目录> --event <事件> [--event <事件>] --format json
```

所有校验器共享 `--target`、`--format`（默认 `text`）、`--strict` 和 `--help`。`--target` 对 `validate-shell.sh`、`validate-comments.sh` 也可为单个脚本；`--event` 仅供统一入口和依赖检查。CLI 从自身目录定位框架，不从目标执行代码，也不访问目标的 Git 或网络。只校验自有 Skill，不将业务语言当作 Skill 自动化。

| 命令 | 负责 |
| --- | --- |
| `validate-skill.sh` | Skill/包入口、元数据、必需框架文件 |
| `validate-contract.sh` | 注册索引、模块字段、正文段落、框架版本一致性 |
| `validate-dependencies.sh` | 模块图、消费者声明、SemVer、触发选择及加载顺序 |
| `validate-shell.sh` | 文件类型、解释器、命令、语法、静态和格式 |
| `validate-comments.sh` | 注释位置、三维字段和多行映射 |
| `validate-all.sh` | 汇总所有适用检查 |

| 退出码 | 含义 |
| --- | --- |
| 0 | 所运行的机器检查通过；不表示注释语义或宿主接入通过 |
| 1 | 规范违规（含禁用解释器、注释缺失、覆盖强制规则） |
| 2 | CLI 参数错误 |
| 3 | 数据或模块契约格式不合法 |
| 4 | 框架或模块依赖无法解析 |
| 5 | 版本范围不匹配 |
| 6 | 模块依赖成环 |
| 7 | 缺少必要工具或版本不适用 |
| 8 | 校验器内部/文件访问错误 |

统一入口记录各适用检查，退出码取执行顺序中首个失败；无法安全继续的检查标为 `blocked`。JSON 含 `schema_version`、`framework_version`、`skill`、`status`、`checks`、`violations` 和 `load_order`（依赖检查时）。违规含 `rule_id`、`severity`、`file`、`message`，能定位时含 `line`。状态区分 `passed`、`failed`、`not_applicable`、`not_verified`、`blocked`；JSON 输出仍需 `jq`。

工具要求：Bash 3.2+、常规系统工具、`jq` 1.6+、[Mike Farah yq](https://github.com/mikefarah/yq) v4（非 Python 同名工具）、支持 Bash/POSIX AST 的 `shfmt` 3.x、ShellCheck。缺基础工具或 AST 工具时报错；非严格模式仅允许 **ShellCheck 缺失**时把静态检查标为 `not_verified`，不可交付。`--strict` 是交付入口。当前没有可靠的 Zsh AST 支持，显式 Zsh 脚本会阻塞严格验证，不能用 Bash 结果替代。

校验器不执行目标脚本；AST 能发现常见间接命令和静态 `-c`，不能证明运行时反射、外部 CLI 插件或业务工具链没有动态解释行为。注释结构由机器检查，中文表达、事实准确性和原因由人工/Agent 复核；手工门禁不得自动改写成 `passed`。
