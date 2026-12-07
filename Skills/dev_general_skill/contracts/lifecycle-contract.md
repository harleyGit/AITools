# 生命周期契约 1.0.0

`INIT → RESOLVE → LOAD → ACTIVATE → EXECUTE → VALIDATE → COMPLETE`

- `INIT`：确认任务、范围、变更前状态和更高优先级规则。
- `RESOLVE`：定位框架、消费者声明和适用事件；未知依赖、冲突或版本不兼容使相关工作进入 `BLOCKED`。
- `LOAD` / `ACTIVATE`：先读基础策略与始终触发模块；按依赖顺序读取其他适用模块和需要的资料。
- `EXECUTE`：执行业务；发现新的任务事件时先补齐其依赖再继续。
- `VALIDATE`：核对实际结果和所需证据；失败进入 `REPAIR → VALIDATE`，无法补齐进入 `BLOCKED`。不得直跳 `COMPLETE`。
- `COMPLETE` / `BLOCKED`：均按回复与输出模块交代实际结果、未验证状态和影响。只读任务按适用模块核对事实，不执行无关变更检查。
