---
id: general.theme
version: "1.0.0"
contract_version: "1.0.0"
description: 从项目语义 token 实施 Web/iOS 明暗主题与无障碍。
activation: theme_task
enforcement: recommended
dependencies: []
---

# 主题与颜色

## Inputs
项目品牌、主题入口、平台和要覆盖的交互状态。

## Outputs
从单一主题源映射的组件、图表和状态颜色。

## Rules
- 从现有入口查品牌原色、语义 token、交互状态，不在业务组件重复硬编码品牌 HEX，也不因局部配色引入 Provider、依赖或主题系统。
- Web 复用实际 CSS 变量和组件库映射；SSR 使用项目首屏主题初始化。iOS 用现有动态语义色或 Asset Catalog 明暗变体，核对实际容器和 trait 更新。
- 主题中的信息、成功、警告、危险各用合适的语义 token，保留不依赖颜色的文本或图形提示；用不同 token 表达选中、悬停与焦点。装饰分割线与有识别要求的状态边界不是同类用途。

## Validation
覆盖浅色、深色及跟随系统的切换与状态（默认、hover、active、focus、选中、禁用）；核对手动模式不会被系统覆盖。以实际前景、背景及叠加效果对照适用 WCAG AA 条款：普通文本 `4.5:1`、大文本 `3:1`、用于识别控件或状态的必要非文字信息通常 `3:1`。检查键盘焦点可见且错误不只靠颜色。

## Failure Policy
`REPORT_LIMITATION`：未经渲染和对比度验证不宣称无障碍通过。
