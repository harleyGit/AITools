# AI 技能说明

| 技能 | 用途 |
| --- | --- |
| [dev_general_skill](Skills/dev_general_skill/SKILL.md) | Git 提交约定、统一回复前缀与交付格式 |
| [MLC 工程技能](Skills/mlc-engineering/README.md) | Go、React、iOS、架构、安全、测试和主题；按任务选择专题 |
| [ffmpeg-tools](Skills/ffmpeg-tools/SKILL.md) | 拼图、下载视频、一图一页的 A4 PDF |
| [macos-app-uninstaller](Skills/macos-app-uninstaller/SKILL.md) | macOS 应用卸载、只读扫描和缓存清理 |
| [StudyNotes 的笔记整理配置](#笔记整理技能study-note-cleanup) | 独立项目的调用说明，不是本仓库新增的技能 |

<a id="PPT技能codex-primary-runtime"></a>

## Codex 随附技能

`Skills/.system/` 和 `Skills/codex-primary-runtime/` 为 Codex 随附资源，不与自维护技能合并。[slides](Skills/codex-primary-runtime/slides/SKILL.md) 和 [spreadsheets](Skills/codex-primary-runtime/spreadsheets/SKILL.md) 分别处理 PPT 和 Excel，依赖 Codex 运行时的 `@oai/artifact-tool`。

<a id="开发通用技能dev_general_skill"></a>

## 开发通用

每轮首次回复前加载 [dev_general_skill](Skills/dev_general_skill/SKILL.md)。旧名称 [output](Skills/mlc-engineering/common/output/SKILL.md) 只作兼容跳转，回复和提交规范不在其他技能重复维护。

<a id="视频、图片ffmpeg-tools"></a>

## 媒体工具

示例 `$ffmpeg-tools 把这个目录的图片整理成 A4 PDF，每页一张`。媒体脚本、终端用法和 ZIP 安装说明均在同一 Skill 中。[FFmpeg 脚本手册](Skills/ffmpeg-tools/scripts/README.md)

## macOS 清理和本机工具箱

应用卸载、废纸篓恢复、缓存裁剪和只读扫描统一由 `macos-app-uninstaller` 提供。[macOS 清理脚本手册](Skills/macos-app-uninstaller/scripts/README.md)

HG 工具箱在本机网页中调用这两个 Skill。双击 `HGOperation_web/hgStart.command` 启动。[HG 工具箱使用说明](HGOperation_web/hgREADME.md)

> <h1 id="笔记整理技能study-note-cleanup">笔记整理技能study-note-cleanup</h1>
<br/>

> <h2 id="StudyNotes 自然语言触发配置">StudyNotes 自然语言触发配置</h2>

`study-note-cleanup` skill 支持自然语言触发，无需每次手动写 `使用 study-note-cleanup`。只需说"整理下 xxx.md"即可自动匹配。

<br/>

> <h3 id="触发方式">触发方式</h3>

| 用法 | 示例 |
|------|------|
| **最短触发** | `整理下 xxx.md` |
| **指定输出文件** | `整理下 old.md，输出成 new.md` |
| **明确 StudyNotes 风格** | `把 xxx.md 整理成 StudyNotes 风格` |
| **覆盖原文件** | `整理下 xxx.md，直接覆盖原文件` |
| **压缩整理** | `压缩 xxx.md 为清晰笔记` |
| **显式调用 skill** | `使用 study-note-cleanup 整理 xxx.md`（最稳，但不常用） |

常用自然语言触发词：

- `整理 xxx.md`
- `整理下 xxx.md`
- `整理笔记`
- `优化 md`
- `整理成 StudyNotes 风格`

<br/>

> <h3 id="配置要点">配置要点</h3>

**两处配置缺一不可：**

**1. `.ai_skill/study-note-cleanup/SKILL.md` 的 description**

需包含中文自然语言触发词，例如：

```yaml
description: 当用户说"整理下 xxx.md"、"整理笔记"、"优化 Markdown 笔记"、"压缩 AI 生成的中文笔记"、"整理成 StudyNotes 风格"时使用。把冗长中文 Markdown 整理成 StudyNotes 风格笔记，包含目录、HTML heading anchors、核心代码优先、压缩解释、保留示例和技术准确性。
```

**2. `AGENTS.md` 的 Available Skills 里补触发规则**

```markdown
- 当用户说"整理下 xxx.md"、"整理笔记"、"优化 md"、"压缩笔记"、"整理成 StudyNotes 风格"时，默认使用 `.ai_skill/study-note-cleanup/SKILL.md`。
```

改完后，Codex/OpenCode 看到"整理下 xxx.md"这类请求会自动使用该 skill。

## 资料

- [张雪峰 Skill](https://github.com/alchaincyf/zhangxuefeng-skill?tab=readme-ov-file#安装)
- [Pus-skill](https://pua-skill.pages.dev/#install)
