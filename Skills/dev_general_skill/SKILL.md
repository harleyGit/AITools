---
name: dev_general_skill
description: Use in Codex CLI and OpenCode CLI before the first user-facing reply of each turn. Defines the prefix for every reply and the final format for all tasks, including Git commits, Q&A, and read-only or blocked tasks. Also use for Git commit messages and repository contribution rules.
---

# Dev General Skill

## 回复前缀

- 每次面向用户的回复必须原样以 `‌[BóYí](๑•̀ㅂ•́)و✧` 开头，前面不加标题、空行或代码围栏；每条回复只加一次。
- 进度说明和澄清问题也必须带此前缀，但不需要展开最终回复结构。

## Final Output Convention

**所有最终回复均使用下列格式。** 不论是 Git 提交、拟提交信息、代码修改、纯问答、只读分析还是受阻任务，都必须保留第 1–6 项的编号、标题和顺序，不合并或省略。统一前缀之后先写实际结论，再逐项交代。

1. **修改了哪些文件**：列实际路径；本轮无文件改动时写“未修改文件”。
2. **做了什么改动**：写已完成的工作，区分未完成事项。Git 提交任务在这里写实际提交结果；只拟消息时注明未提交。
3. **为什么这样改**：写改法或结论的依据；无改动时说明本轮判断或阻塞原因。
4. **准确性检查结果**：写实际核对的内容和结果；不能把推测、计划或技能加载当成验证通过。
5. **潜在影响**：有影响时说明兼容性、数据、安全、性能或运维边界；无则写“无”。
6. **格式化/编译/测试说明**：写实际执行的检查和结果；未执行时写明原因。可引用第 4 项的已有结果，不必重复。
7. **后续优化建议（可选，按收益排序）**：只有存在明确建议时才列。

发送前检查实际正文：是否以统一前缀开头，第 1–6 项是否齐全、顺序是否正确，未执行或受阻的事项是否明确写出。Git 提交消息本身仍使用下方约定，不套聊天回复模板。

## Git Commit Convention

When committing code to a git remote repository or creating local commits intended for sharing, use this commit message format:

```text
<type>: <emoji> <description>
```

Type and emoji mapping:

- `feat`:  New feature
- `fix`:  Bug fix
- `docs`:  Documentation change
- `style`:  Code formatting change that does not affect runtime behavior
- `refactor`:  Refactor that is neither a new feature nor a bug fix
- `test`:  Add or update tests

Examples:

```text
feat:  新增用户登录功能
fix: 💯 修复登录验证逻辑错误
docs: 🍎🧩 更新API文档
style: 🍄 格式化代码缩进
refactor: 🍀 重构用户服务层
test: ☔️ 添加用户模块单元测试
```

## Commit Checklist

1. Inspect `git status` before staging or committing.
2. Review staged and unstaged diffs before writing the commit message.
3. Do not commit secrets, credentials, `.env` files, tokens, or generated artifacts unless the user explicitly approves and the repository expects them.
4. Prefer the smallest accurate commit type.
5. Keep the description concise and focused on the purpose of the change.
6. Do not push to remote unless the user explicitly asks.
