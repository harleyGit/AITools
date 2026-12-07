# 消费者契约 1.0.0

消费者在 Skill 根目录（或多入口包根目录）保存 `skill-dependencies.yaml`。用[依赖模板](../templates/skill-dependencies.template.yaml)声明 `schema_version`、`skill`（`name`、`version`，多入口包另有 `kind: bundle`）、`framework`（`name`、`version`）、`modules`（唯一 `{id, version}` 列表）和 `policy`。包根使用 `README.md`，包中入口各有 `SKILL.md`，共用一份声明；普通 Skill 根必须有 `SKILL.md`。

1. 优先加载平台中的 `dev_general_skill` 并取得真实目录；同一仓库内可读取已知相对路径回退。找不到框架或无法确定版本，停止依赖它的工作并说明阻塞。
2. 读取全局规则和注册表。继承所有 `required` 模块的适用事件（即使未显式声明）；消费者声明只为选择推荐模块、显式调用能力或加版本约束，不能关闭继承。按实际任务选择事件；Go 专题、数据库等只在相关场景启用。
3. 对所有声明校验版本和可解析性，实际读取仅限适用模块、显式选中的模块（以其事件启用）及递归依赖。依赖先读、同一文件只读一次。`validate-dependencies.sh --event <事件>` 可输出相应顺序；多个事件重复传参。
4. `inherit_global: true`、`allow_required_override: false`、`validate_before_completion: true` 固定。不得声明本地 `general.*` 模块或替换公共正文；项目特例只描述项目事实或追加约束。

版本使用无预发布/构建号的 SemVer `MAJOR.MINOR.PATCH`。范围支持精确值（可带 `=`）、`^` 和由空格分隔的 `> >= < <=` 交集；不支持 `*`、`||`、逗号或缩写。`^1.2.3` 允许同主版本，`^0.2.3` 允许同次版本，`^0.0.3` 只允许该补丁版本；都不能低于下界。声明版本不兼容时禁止回退为“尽量加载”。
