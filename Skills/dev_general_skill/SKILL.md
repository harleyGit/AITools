---
name: dev_general_skill
description: Shared development framework for Codex CLI and OpenCode CLI. Load before the first user-facing reply of each turn and for development, Git, documentation, or Skill tasks. Resolve only applicable modules.
---

# Dev General Skill

这是通用工程框架；`MODULE.md` 是公共能力，不是独立 Skill。所有相对路径从本入口所在的真实目录解析。

1. 先读[全局策略](policies/global-policy.md)和[模块注册表](registry/modules.yaml)。首次回复前加载 `general.reply`、`general.output`、`general.security`；本轮已读且未变更则复用。
2. 有消费者时读其 `skill-dependencies.yaml`。按[消费者契约](contracts/consumer-contract.md)和[生命周期](contracts/lifecycle-contract.md)选任务事件、补齐依赖，再按依赖顺序读取适用模块。普通问答不读取其他模块；详细参考和模板仅按需读。
3. 完成前按[校验协议](contracts/validation-contract.md)执行适用检查。Skill 变更运行 `bash scripts/validate-all.sh --target <目标目录> --strict`；未通过或缺少必检证据时报告阻塞，不能宣称完成。

[接入示例与平台发现](references/module-usage.md) · [现有技能迁移](references/migration-guide.md)
