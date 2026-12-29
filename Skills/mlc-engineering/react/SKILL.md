---
name: react
description: MLC_React 定制入口；处理 JSX/JSDoc、HG 组件、后端接口对接或主题，其他 React 项目使用 dev_general_skill。
---

# MLC_React

确认目标项目 `AGENTS.md` 与实际版本。按 [MLC 框架接入](../README.md#加载公共框架)启用 [`general.react`](../../dev_general_skill/modules/react/MODULE.md)（`react_task`）及 [项目附加规则](../policies/project-development.md)；配色另读 [MLC 主题](../theme-color/SKILL.md)。

## 项目组件契约

- 使用 JavaScript/JSX，不能引入或改写为 TypeScript、TSX 或 `.d.ts`。用命名 JSDoc typedef、`@returns` / `@type` 支持跳转；JSX 无法定位嵌套配置时，在组件目录增加 `hg_xxx_contract.js`，从中导出字段默认值和不改写入参的辅助函数。
- 对受影响的声明写中文注释，覆盖类组件 state、实例/静态字段，以及函数组件的 state、ref、局部值、派生值和参数；解构逐字段说明或引用已有字段注释。不另抄默认值，注明适用的单位、初值、空值、枚举和生命周期。
- 页面内容面板默认距内容容器顶部 `32px`、左右各 `24px`、底部 `16px`。页面自行提供外间距时复用 `src/modules/hg_responsive/hg_responsive.css` 的 `--hg-page-content-padding`，由顶栏布局处理屏幕安全区。在 `src/modules/router/hg_route_layout.js` 的对应路由配置中设置 `contentPadding: "page"`，避免叠加内边距。
- 左侧栏、右内容的页面复用 `src/components/hg_layout/hg_sidebar_layout.jsx` 中的 `HGSidebarLayout`，用 `sidebar` 传入侧栏、用 `children` 传入内容。视口小于 `1024px` 时侧栏移到内容上方，沿用同一外间距。

## 对接与占位

- 对接新增或修改的 MLC_GO 接口，按 [Go 返回码规则](../go/api/SKILL.md)先查 `MLC_GO/internal/response/`，对齐 HTTP 状态、业务码、旧协议协商及安全提示。
- 类目列表的缺图沿用 `HGIconPage type="image-broken"`（`src/components/hg_icon/svg/image-broken.svg`），按现有约定铺满 72×72px 缩略图占位，不显示“无图”；保持有图分支不变。
