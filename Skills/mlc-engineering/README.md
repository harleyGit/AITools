# MLC 工程技能

此目录只承载 MLC_GO、MLC_React 和 MLC iOS 的定制规则。项目事实、版本、目录及硬约束以目标项目 `AGENTS.md` 和当前实现为准；通用方法归 [dev_general_skill](../dev_general_skill/SKILL.md)，不在这里复制。

## 加载公共框架

每个入口共用本包的 [skill-dependencies.yaml](skill-dependencies.yaml)。先通过宿主加载 `dev_general_skill`；不可调用时读取 [相邻框架入口](../dev_general_skill/SKILL.md)。按其消费者契约继承全局规范，并只加载本次事件及入口点名的模块。框架不可读时报告阻塞，不用 MLC 项目规则替代公共规则。

| 入口 | 此处定义的内容 |
| --- | --- |
| [Go](go/SKILL.md) | MLC_GO 路由与返回码、迁移授权、统计和弹幕 |
| [React](react/SKILL.md) | MLC_React 的 JS/JSX 约定、组件契约、后端对接和缺图 |
| [iOS](ios/SKILL.md) | MLC iOS 项目检查入口及 MLC 主题联动 |
| [主题](theme-color/SKILL.md) | MLC 品牌色、令牌、深浅色实现 |
| [项目附加规则](policies/project-development.md) | MLC 的业务中文说明、字段注释及 Go/Web 测试授权 |

`common/` 只兼容已有的 `architecture`、`engineering-workflow`、`code-review`、`security`、`testing`、`output` 调用。兼容入口只转到框架，不定义公共规则；新引用直接使用注册表中的模块 ID。

## 平台接入与验证

现有项目仍可保持只注册本目录，经上述相邻文件加载框架。新的 OpenCode V2 配置建议同时注册两者（用真实的 `Skills` 父路径）：

```json
{
  "$schema": "https://opencode.ai/config.json",
  "skills": [
    "/path/to/Skills/dev_general_skill",
    "/path/to/Skills/mlc-engineering"
  ]
}
```

[OpenCode V2](https://opencode.ai/docs/skills) 的扫描在包含 `SKILL.md` 的目录停止；Go 专项以相对链接按需读取，不需额外注册。不要为 Git、回复或通用方法新增同名入口。Codex 的目录发现与 `AGENTS.md` 接法见[框架接入说明](../dev_general_skill/references/module-usage.md)。

从 `Skills/` 运行 `bash dev_general_skill/scripts/validate-all.sh --target mlc-engineering --strict`；验证项目配置时从目标项目执行 `opencode api get /api/skill` 并核对返回的 location 与入口，技能注册不等于业务测试。
