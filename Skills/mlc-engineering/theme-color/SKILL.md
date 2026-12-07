---
name: theme-color
description: 仅用于 MLC Web/iOS 的品牌色、主题 token 和明暗模式；通用选色与无障碍使用 dev_general_skill。
---

# MLC 主题色与明暗模式

## 先查项目主题

按 [MLC 框架接入](../README.md#加载公共框架)启用 [`general.theme`](../../dev_general_skill/modules/theme/MODULE.md)（`theme_task`），再选用下列品牌规则。

- MLC_React 优先用 `HGThemeUtils.getCssVar(token)` 获取全局 CSS 变量名，再用 `var(...)`；预览页变量名不能当作全局名，例如 `priceRed` 的全局名是 `--hg-color-price-red`，`warning` 是 `--color-warning`。不为此引入 Ant Design。
- 仅需理解 MLC 色板在客户端 React 中的映射时读 [CSS 与 ThemeProvider 示例](references/react-theme-example.md)；示例不是新增主题入口，也不是色表的定义源。

## 品牌与组件

| 场景 | 选色原则 |
| --- | --- |
| 保存、主操作、品牌展示 | 统一用保存按钮蓝 `#1677FF`；浅色主题蓝底白字，深色主题浅蓝底配深字。`#4096FF` 是浅色悬停参考色，不保证与白字的对比度。 |
| 高光、进度与动效 | 电光蓝 `#28B4F5` 少量点缀；不替代主色或状态色。 |
| AI | 星云蓝紫 `#8185F4` 用于图标、推荐与浅紫卡片；AI 生成按钮参考 `#6569D8` / 悬停 `#565AC4`，动效可用电光蓝或蓝紫渐变。 |
| 浅色容器 | 页面 `#F0F7FF`、卡片与弹层 `#FFFFFF`、正文 `#172B4D`、边框 `#D6E7F9`；冰海浅蓝 `#89C8FF` 和辅助浅蓝 `#5FA8FF` 用于点缀。 |
| 深色容器 | 深蓝 `#0F2440` 为页面与侧栏、`#172B4D` 为表面；沿用项目对应的明暗背景、文字、边框和选中态，不反转浅色值。 |
| 状态反馈 | 信息、成功、警告、危险各用对应语义 token；警告与危险动作保留可辨识提示，不能只依赖颜色。 |

导航选中用浅蓝背景配深蓝字，表格选中与悬停分别使用状态 token；链接、输入焦点与开关沿用项目主交互色。通用分割线和有识别要求的控件边界不是同一种用途。

## 中信红：原值保留，按场景使用

维持全站主品牌蓝。价格、金额、上涨行情、警示、活动及其相关操作按语义选用下列红色，不合并近似色。通常用 `warning` / `danger` 表达警告与错误；选择契合当前主题且可读的组合。

| Token | HEX | 用途 |
| --- | --- | --- |
| `zhongxinBrandRed` | `#EA494A` | 活动品牌展示 |
| `zhongxinBackgroundRed` | `#E8423A` | 红色主题背景 |
| `zhongxinAccentRed` | `#EC6767` | 图标与柔和强调 |
| `kLineRed` | `#C53225` | 上涨 K 线 |
| `buttonRed` | `#E64642` | 红色场景操作 |
| `buttonRedStrong` | `#DA332A` | 深红按钮，白色小字优先候选，仍要测对比度 |
| `buttonRedSoft` | `#EB5B55` | 辅助按钮、弱强调 |
| `buttonRedBright` | `#E84038` | 重点操作、高亮 |
| `priceRed` | `#E83E36` | 价格、金额、重点警示文字 |
| `indexRiseRed` | `#D65E53` | 指数上涨数字与标签 |

## 验收

- 按 `general.theme` 验收表格、弹层、图表以及涨跌状态。浅色主蓝上的白色小字不一定达标，优先采用已有更深状态 token，不擅改品牌基准。
