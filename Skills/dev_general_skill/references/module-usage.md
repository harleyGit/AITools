# 选择、验证与平台接入

## 选择模块

从[框架入口](../SKILL.md)开始。普通问答只读 `reply`、`output`、`security` 的正文，不读工程安全细则。开始编写文件、处理 Git、架构设计等，再从[注册表](../registry/modules.yaml)选择实际事件；先读依赖，再读本模块。实现任务包括 `implementation`，如改 Go HTTP 入口，另选 `go_api`，需要评估范围外的其他方法时才加事件。

消费者先复制 [Skill 模板](../templates/SKILL.template.md) 与 [声明模板](../templates/skill-dependencies.template.yaml)，调整名称和适用模块。`required` 事件由框架继承；依赖版本不可放宽到不受支持的契约。多个调用入口共用一个包根清单，不为每个入口复制。

从仓库 `Skills/` 运行：

```bash
bash dev_general_skill/scripts/validate-dependencies.sh --target mlc-engineering --event go_api --event implementation --format json
bash dev_general_skill/scripts/validate-all.sh --target dev_general_skill --strict
bash dev_general_skill/scripts/validate-all.sh --target mlc-engineering --strict
bash dev_general_skill/tests/run-tests.sh
```

脚本退出码和工具见[校验契约](../contracts/validation-contract.md)；注释语义、对外副作用及宿主行为须独立复核。CI 应显式运行严格入口，不把 Markdown 说明当成可执行运行时约束。

## Codex CLI

- 按官方 [Build skills](https://developers.openai.com/codex/build-skills) 用项目或用户的 `.agents/skills` 发现框架目录，可链到仓库内的真实目录；已有安装用实际入口核对，避免同时注册两份同名目录。保留原 ID `dev_general_skill`，可用 `$dev_general_skill` 显式调用。
- 全局规则在 `${CODEX_HOME:-$HOME/.codex}/AGENTS.md`（非空 `AGENTS.override.md` 优先），项目规则从仓库根到当前目录合并。需自动引导时有授权才合并 [AGENTS 片段](../templates/AGENTS.template.md)，位置以 [Codex AGENTS.md](https://developers.openai.com/codex/agent-configuration/agents-md)为准。
- `codex --version` 确认宿主版本。若支持 `codex debug prompt-input`，可核对可见入口与规则，或用 app-server `skills/list` 核对实际 `SKILL.md` 路径。优先用临时 `CODEX_HOME` 做探测：初始化可能刷新随附技能，尤其不要让测试的 `skills/` 指向仓库的技能父目录。入口发现、正文读取和模型实际遵循是三个独立检查。

## OpenCode CLI V2

- 用 [V2 skills](https://opencode.ai/docs/skills) 的目录发现或在配置的 `skills` 数组中注册框架根目录。MLC 作为另一个目录注册；现有只注册 MLC 的项目可由相邻路径读取框架。OpenCode 的扫描在有 `SKILL.md` 的目录停止，`MODULE.md` 不单独注册。
- [V2 规则](https://opencode.ai/docs/rules)支持 `~/.config/opencode/AGENTS.md` 或当前配置根的全局规则，另合并项目规则。合并 [AGENTS 片段](../templates/AGENTS.template.md)需要授权，不将所有模块正文写进 `instructions`。
- 用 `opencode --version`、`opencode api get /api/skill`（确认返回 location）、`@dev_general_skill` 或显式加载核对入口。已有配置和隔离配置的结果分开记录。

两种 CLI 只发现或加载原生 Skill 入口。注册表、模块选择、依赖和交付门禁是此框架契约；仅凭发现结果不能宣称自动执行。没有权限修改全局规则时，使用项目规则、已有引用或显式调用，不绕过验证。
