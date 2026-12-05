# MLC 工程技能

本目录由 AITools 仓库统一维护，供 MLC_GO、MLC_React 和 MLC 按任务复用。不复制公共技能到项目，不使用 `instructions` 强制加载技能正文。

## 三层职责

| 入口 | 职责 | 加载方式 |
| --- | --- | --- |
| 项目根 `AGENTS.md` | 项目说明、实际版本、目录、架构、命名、禁止事项、测试与启动入口、关键依赖 | OpenCode 项目规则 |
| 项目根 `opencode.json` | 声明公共技能搜索路径，不承载工程规则正文 | 启动时读取配置 |
| 本目录 `**/SKILL.md` | 通用或技术专题的操作方法，按描述匹配当前任务 | 先发现技能元数据，命中任务后调用 skill 加载正文 |

项目特有约束以当前项目 `AGENTS.md` 为准；公共技能不得改变项目技术栈。不要为所有任务预先读取全部技能。

## 按问题选择入口

| 任务示例 | 先读 | 应得到的结果 |
| --- | --- | --- |
| 直播间千万在线，如何选架构、估机器数？ | [architecture](common/architecture/SKILL.md) · [容量算例](common/architecture/references/live-room.md) | 分开估算连接、发布、广播与重连，指出先触顶的资源、缺少的测量和灰度停线条件。 |
| Go 历史表已有数亿行，翻到后面越来越慢 | [Go → MySQL](go/mysql/SKILL.md) | 从游标、索引和扫描/返回行数验证瓶颈；需要跨库迁移时再设计回填、对账与切读。 |
| React 信息流越滑越卡，或 iOS 列表快速滑动出现错图 | [React](react/SKILL.md) 或 [iOS](ios/SKILL.md) | 先定位浏览器长任务、昂贵渲染或真机复用/解码，再比较同场景的体验指标。 |
| 只改组件默认值或局部布局 | 对应平台技能 | 沿用现有契约与项目验证方式，无须展开全站容量设计。 |

## 目录

```text
mlc-engineering/
├── README.md
├── common/
│   ├── architecture/
│   │   ├── SKILL.md
│   │   └── references/live-room.md
│   ├── engineering-workflow/SKILL.md
│   ├── code-review/SKILL.md
│   ├── security/SKILL.md
│   ├── output/
│   │   ├── SKILL.md
│   │   └── 06-output.md
│   └── testing/SKILL.md
├── go/
│   ├── SKILL.md
│   ├── development/SKILL.md
│   ├── api/SKILL.md
│   ├── concurrency/SKILL.md
│   ├── redis/SKILL.md
│   ├── mysql/SKILL.md
│   ├── kafka/SKILL.md
│   ├── clickhouse/SKILL.md
│   ├── statistic/SKILL.md
│   └── danmaku/SKILL.md
├── react/SKILL.md
├── ios/SKILL.md
└── theme-color/SKILL.md
```

共 19 份 `SKILL.md`，`name` 与所在末级目录相同且在本目录唯一。`statistic`、`danmaku` 仅用于 MLC_GO 对应业务；其他技能遵循自身任务触发描述。HTTP 接口方法统一归 `api`，统计统一归 `statistic`，不建立重复 `http`、`static` 或第二份 ClickHouse 技能。

## OpenCode 配置

三个工程通过项目配置引用本目录。OpenCode V2 的配置示例（现有工程使用兼容写法 `skills.paths`，路径相同）：

```json
{
  "$schema": "https://opencode.ai/config.json",
  "skills": {
    "paths": ["~/HGFiles/GitHub/AITools/Skills/mlc-engineering"]
  }
}
```

按 [V2 发现规则](https://opencode.ai/docs/skills)，扫描在含 `SKILL.md` 的目录停止。只注册上述根路径时，本库有 10 个可直接调用的入口：`common/` 下的 6 个，以及 `go`、`react`、`ios`、`theme-color`。另外 9 个 Go 专题从 [Go 入口](go/SKILL.md) 按相对链接读取；若确需按各自 ID 直接调用，再把本库的 `go/` 加为第二个搜索路径。其他机器按实际仓库位置调整路径。

每次回复必须遵循 [output](common/output/SKILL.md) 的前缀要求。回答问题或完成本轮工作后、发送最终回复前，必须执行 [06-output.md](common/output/06-output.md)，纯问答、无文件改动和受阻任务也适用。`SKILL.md` 提供可发现的入口，`06-output.md` 集中维护交付正文，不在各语言技能复制。技能未在当前客户端注册时按上述路径读取并执行。

提交约定继续复用相邻的 `../dev_general_skill/SKILL.md`；涉及提交时按此路径读取，不在各语言技能复制一套提交规范。`output` 补充并细化其中的最终回复要求。

MLC 的 Claude、Cursor、Antigravity 规则入口引用项目 `AGENTS.md`，仅在相关任务读取 iOS 技能。其他客户端不保证识别 OpenCode 配置，需要独立验证其加载方式。

## 维护

- 本技能库不需要独立 `AGENTS.md`；维护说明集中在本文，项目硬约束仍由三个工程各自的 `AGENTS.md` 承载。
- 技能文件固定为 `SKILL.md`，frontmatter 包含与末级目录一致的小写连字符 `name` 和具体任务触发 `description`；项目专用技能在描述中限定范围。
- 项目事实变更只更新对应项目规则；方法变更只更新其所属技能。通用安全、工作流、测试及审查方法统一维护在 `common/`。
- 新增前先确认现有专题不能承接；合并或删除前确认独有约束的归属，不保留重复副本或悬空引用。
- 项目版本以实际 manifest、锁文件或工程配置为准；本目录只有 Markdown，无独立构建或服务启动命令。

## 验证

1. 检查三个工程的 `opencode.json` 可解析，技能搜索路径能解析到本目录，没有强载技能正文的 `instructions`。
2. 检查每个技能 frontmatter 的 `name`、`description`、名称唯一性以及引用目标存在。
3. 从各项目根运行 `opencode api get /api/skill`（V2），按本库 `SKILL.md` 的实际路径核对可调用入口；不要把全局技能、根 README 或经链接读取的 Go 专题混入数量。
4. 在项目会话按上表选一个任务，验证对应入口及引用正文能加载；必要时 `/reload` 刷新配置。技能发现、正文加载、业务测试是三种不同验证。
5. 执行相关仓库的 `git diff --check`。规则或配置变更不等于业务构建已通过；如运行业务测试，记录实际命令、环境和结果。

公共技能更新会影响所有引用它的新会话。保留已有工作区和暂存区改动，不自动提交、推送或修改用户全局配置。
