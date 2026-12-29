# React 明暗主题参考示例

仅用于没有现成主题的 **客户端渲染 React** 场景，说明变量、组件样式和系统主题如何配合。已有主题的项目按 [主题规则](../SKILL.md) 复用真实入口，不照抄示例变量名、目录或组件形态。以下示例不代表已通过可访问性验收。

## 1. `src/theme/tokens.css`

```css
:root,
[data-theme="light"] {
  color-scheme: light;

  /* ===== 1. 品牌基础色 ===== */
  --brand-glacier: #3478F6;
  --brand-electric: #28B4F5;
  --brand-sky: var(--brand-glacier);
  --brand-nebula: #8185F4;
  --brand-ocean: #89C8FF;

  /* ===== 2. 柔和辅助色 ===== */
  --brand-ice: var(--brand-ocean);
  --brand-sky-light: #5FA8FF;
  --brand-frost: #CFF0FF;

  /* ===== 3. 主交互 ===== */
  --color-primary: var(--brand-glacier);
  --color-primary-hover: #4096FF;
  --color-primary-active: var(--brand-glacier);
  /* 主按钮使用品牌蓝，悬停时改用深色文字。 */
  --color-primary-action: var(--color-primary);
  --color-primary-hover-text: var(--color-text-title);
  --color-primary-soft: #EAF4FF;

  /* ===== 4. 次级交互 ===== */
  --color-secondary: var(--brand-glacier);
  --color-secondary-hover: #4096FF;
  --color-secondary-soft: #EDF4FF;

  /* ===== 5. 电光强调 ===== */
  --color-accent: var(--brand-electric);
  --color-accent-hover: #17A2E0;
  --color-accent-soft: #E6F8FF;
  --color-accent-action: #6569D8;
  --color-accent-action-hover: #565AC4;

  /* ===== 6. AI 专属 ===== */
  --color-ai: var(--brand-nebula);
  --color-ai-hover: #6569D8;
  --color-ai-soft: #F0F0FF;
  --color-ai-action: #6569D8;
  --color-ai-action-hover: #565AC4;
  --color-ai-label: var(--color-ai-action-hover);

  /* ===== 7. 页面背景 ===== */
  --color-bg-page: #F0F7FF;
  --color-bg-surface: #FFFFFF;
  --color-bg-subtle: #F6FAFF;
  --color-bg-hover: #F2F8FF;
  --color-bg-selected: #EAF4FF;
  --color-bg-selected-text: var(--color-text);
  --color-bg-disabled: #F1F5F9;

  /* ===== 8. 文本 ===== */
  --color-text: #172B4D;
  --color-text-title: #0F2440;
  --color-text-secondary: #61758E;
  --color-text-muted: #71849B;
  --color-text-inverse: #FFFFFF;
  --color-link: var(--color-primary-active);

  /* ===== 9. 边框 ===== */
  --color-border: #D6E7F9;
  --color-border-strong: #B5D0ED;
  --color-border-focus: var(--brand-glacier);
  --color-focus-indicator: var(--color-primary-active);

  /* ===== 10. 状态语义 ===== */
  --color-success: #16835D;
  --color-success-soft: #E8F8F0;
  --color-success-label: #116548;
  --color-warning: #C53225;
  --color-warning-soft: #FFF0F2;
  --color-danger: #DA332A;
  --color-danger-soft: #FFF0F2;
  --color-danger-label: var(--color-warning);
  --color-info: var(--color-link);
  --color-info-soft: #EAF4FF;

  /* ===== 11. 深海色 ===== */
  --color-ocean: var(--brand-ocean);
  --color-ocean-hover: #565AC4;
  --color-ocean-border: #8185F4;

  /* ===== 12. 渐变 ===== */
  --gradient-brand: linear-gradient(
    120deg,
    var(--brand-glacier) 0%,
    var(--brand-electric) 55%,
    var(--brand-nebula) 100%
  );

  --gradient-ai: linear-gradient(
    135deg,
    var(--brand-glacier) 0%,
    var(--brand-nebula) 100%
  );

  --gradient-soft: linear-gradient(
    135deg,
    #F0F7FF 0%,
    #E6F8FF 60%,
    #F0F0FF 100%
  );

  /* ===== 13. 视觉系统 ===== */
  --radius-sm: 6px;
  --radius-md: 10px;
  --radius-lg: 14px;
  --radius-xl: 20px;

  --shadow-card:
    0 4px 18px rgb(23 43 77 / 6%);

  --shadow-popover:
    0 12px 32px rgb(23 43 77 / 12%);

  --focus-ring:
    0 0 0 3px rgb(67 139 250 / 22%);

  --transition-fast: 150ms ease;
  --transition-normal: 220ms ease;
}

/* ===== 深色模式 ===== */

[data-theme="dark"] {
  color-scheme: dark;

  --color-primary: #89C8FF;
  --color-primary-hover: #A5D5FF;
  --color-primary-active: #5FA8FF;
  --color-primary-action: var(--color-primary);
  --color-primary-hover-text: var(--color-text-inverse);
  --color-primary-soft: #172B4D;

  --color-secondary: #8DAEFF;
  --color-secondary-hover: #A7C2FF;
  --color-secondary-soft: #172B4D;

  --color-accent: #50C8FA;
  --color-accent-hover: #82DAFF;
  --color-accent-soft: #0F2440;
  --color-accent-action: #50C8FA;
  --color-accent-action-hover: #82DAFF;

  --color-ai: #AAA8FF;
  --color-ai-hover: #C1BEFF;
  --color-ai-soft: #172B4D;
  --color-ai-action: #AAA8FF;
  --color-ai-action-hover: #C1BEFF;
  --color-ai-label: var(--color-ai);

  --color-bg-page: #0F2440;
  --color-bg-surface: #172B4D;
  --color-bg-subtle: #0F2440;
  --color-bg-hover: #61758E;
  --color-bg-hover-text: #FFFFFF;
  --color-bg-selected: #65D9A4;
  --color-bg-selected-text: var(--color-text-inverse);
  --color-bg-disabled: #61758E;

  --color-text: #E0EDFB;
  --color-text-title: #F4F8FF;
  --color-text-secondary: #B8CBE1;
  --color-text-muted: #A8BCD4;
  --color-text-inverse: #0F2440;

  --color-link: #89C8FF;

  --color-border: #89C8FF;
  --color-border-strong: #B5D0ED;
  --color-border-focus: #89C8FF;
  --color-focus-indicator: var(--color-border-focus);

  --color-success: #65D9A4;
  --color-success-soft: #172B4D;
  --color-success-label: var(--color-success);
  --color-warning: #FFD078;
  --color-warning-soft: #172B4D;
  --color-danger: #FF8D9B;
  --color-danger-soft: #172B4D;
  --color-danger-label: var(--color-danger);
  --color-info: #89C8FF;
  --color-info-soft: #172B4D;

  --shadow-card:
    0 4px 18px rgb(0 0 0 / 18%);

  --shadow-popover:
    0 12px 32px rgb(0 0 0 / 30%);

  --focus-ring:
    0 0 0 3px rgb(137 200 255 / 30%);
}
```

## 2. `src/theme/components.css`

```css
.hg-page {
  min-height: 100vh;
  background: var(--color-bg-page);
  color: var(--color-text);
}

.hg-card {
  padding: 20px;
  background: var(--color-bg-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-lg);
  box-shadow: var(--shadow-card);
}

.hg-button {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  min-height: 40px;
  padding: 0 16px;
  border: 1px solid transparent;
  border-radius: var(--radius-md);
  font: inherit;
  font-weight: 500;
  cursor: pointer;
  transition:
    background-color var(--transition-fast),
    border-color var(--transition-fast),
    color var(--transition-fast);
}

.hg-button:focus-visible,
.hg-input:focus-visible {
  outline: 2px solid var(--color-focus-indicator);
  outline-offset: 2px;
  box-shadow: var(--focus-ring);
}

.hg-button:disabled {
  opacity: 0.5;
  cursor: not-allowed;
}

/* 主按钮 */
.hg-button--primary {
  font-size: 1.1875rem;
  font-weight: 700;
  color: var(--color-text-inverse);
  background: var(--color-primary-action);
}

.hg-button--primary:hover:not(:disabled) {
  color: var(--color-primary-hover-text);
  background: var(--color-primary-hover);
}

.hg-button--primary:active:not(:disabled) {
  color: var(--color-text-inverse);
  background: var(--color-primary-active);
}

/* 次级按钮 */
.hg-button--secondary {
  color: var(--color-link);
  background: var(--color-primary-soft);
}

.hg-button--secondary:hover:not(:disabled) {
  color: var(--color-bg-selected-text);
  background: var(--color-bg-selected);
}

/* AI 行动按钮 */
.hg-button--ai {
  color: var(--color-text-inverse);
  background: var(--color-ai-action);
}

.hg-button--ai:hover:not(:disabled) {
  background: var(--color-ai-action-hover);
}

/* 电光行动按钮 */
.hg-button--accent {
  color: var(--color-text-inverse);
  background: var(--color-accent-action);
}

.hg-button--accent:hover:not(:disabled) {
  background: var(--color-accent-action-hover);
}

/* 输入框 */
.hg-input {
  box-sizing: border-box;
  width: 100%;
  min-height: 40px;
  padding: 8px 12px;
  color: var(--color-text);
  background: var(--color-bg-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  font: inherit;
  transition: border-color var(--transition-fast);
}

.hg-input:focus {
  border-color: var(--color-border-focus);
}

/* 标签 */
.hg-tag {
  display: inline-flex;
  align-items: center;
  padding: 4px 10px;
  border-radius: 6px;
  font-size: 12px;
  font-weight: 500;
}

.hg-tag--info {
  color: var(--color-info);
  background: var(--color-info-soft);
}

.hg-tag--ai {
  color: var(--color-ai-label);
  background: var(--color-ai-soft);
}

.hg-tag--success {
  color: var(--color-success-label);
  background: var(--color-success-soft);
}

.hg-tag--danger {
  color: var(--color-danger-label);
  background: var(--color-danger-soft);
}

/* 导航 */
.hg-nav-item {
  display: flex;
  align-items: center;
  padding: 10px 14px;
  color: var(--color-text-secondary);
  border-radius: var(--radius-md);
  text-decoration: none;
}

.hg-nav-item:hover {
  background: var(--color-bg-hover);
}

.hg-nav-item--active {
  color: var(--color-link);
  background: var(--color-primary-soft);
  font-weight: 600;
}

/* 表格 */
.hg-table {
  width: 100%;
  border-collapse: collapse;
  color: var(--color-text);
}

.hg-table th,
.hg-table td {
  padding: 12px 16px;
  border-bottom: 1px solid var(--color-border);
  text-align: left;
}

.hg-table th {
  background: var(--color-bg-subtle);
}

.hg-table tbody tr:hover {
  color: var(--color-bg-hover-text, var(--color-text));
  background: var(--color-bg-hover);
}

.hg-table tbody tr.is-selected {
  color: var(--color-bg-selected-text);
  background: var(--color-bg-selected);
}

/* AI 卡片 */
.hg-ai-card {
  background: var(--color-bg-surface);
  border: 1px solid var(--color-ai);
  border-radius: var(--radius-lg);
  padding: 20px;
}

/* 科技进度条 */
.hg-progress {
  height: 6px;
  overflow: hidden;
  border-radius: 999px;
  background: var(--color-primary-soft);
}

.hg-progress__bar {
  height: 100%;
  background: var(--color-accent);
  border-radius: inherit;
  transition: width var(--transition-normal);
}

@media (prefers-reduced-motion: reduce) {
  .hg-button,
  .hg-input,
  .hg-progress__bar {
    transition: none;
  }
}
```

## 3. `src/theme/ThemeProvider.jsx`

支持浅色、深色、跟随系统三种模式。示例读取浏览器 API，不直接用于 SSR；有 SSR 时按项目现行首屏初始化与水合策略处理。

```jsx
import React, {
  createContext,
  useContext,
  useEffect,
  useState,
} from "react";

import "./tokens.css";
import "./components.css";

const ThemeContext = createContext(null);

const THEME_KEY = "hg-theme-mode";

export function ThemeProvider({ children }) {
  const [mode, setMode] = useState(() => {
    try {
      const saved = localStorage.getItem(THEME_KEY);
      return ["light", "dark", "system"].includes(saved)
        ? saved
        : "system";
    } catch {
      return "system";
    }
  });

  const [systemDark, setSystemDark] = useState(() =>
    window.matchMedia?.("(prefers-color-scheme: dark)")
      .matches ?? false
  );

  useEffect(() => {
    const media = window.matchMedia(
      "(prefers-color-scheme: dark)"
    );

    const update = (event) => setSystemDark(event.matches);

    setSystemDark(media.matches);
    media.addEventListener("change", update);

    return () => media.removeEventListener("change", update);
  }, []);

  const resolvedTheme =
    mode === "system"
      ? systemDark ? "dark" : "light"
      : mode;

  useEffect(() => {
    document.documentElement.dataset.theme = resolvedTheme;
  }, [resolvedTheme]);

  function changeMode(nextMode) {
    if (!["light", "dark", "system"].includes(nextMode)) {
      return;
    }

    setMode(nextMode);

    try {
      localStorage.setItem(THEME_KEY, nextMode);
    } catch {
      // 存储不可用时仍允许本次切换
    }
  }

  return (
    <ThemeContext.Provider
      value={{ mode, resolvedTheme, setMode: changeMode }}
    >
      {children}
    </ThemeContext.Provider>
  );
}

export function useTheme() {
  const context = useContext(ThemeContext);

  if (!context) {
    throw new Error("useTheme must be used in ThemeProvider");
  }

  return context;
}
```

## 4. `src/components/ThemeDemo.jsx`

```jsx
import React from "react";
import { useTheme } from "../theme/ThemeProvider";

export default function ThemeDemo() {
  const { mode, setMode } = useTheme();

  return (
    <main className="hg-page" style={{ padding: 24 }}>
      <div className="hg-card">
        <h2>智能管理平台</h2>
        <p>主按钮蓝主题系统</p>

        <label htmlFor="theme-mode">主题模式</label>
        <select
          id="theme-mode"
          value={mode}
          onChange={(e) => setMode(e.target.value)}
        >
          <option value="light">浅色</option>
          <option value="dark">深色</option>
          <option value="system">跟随系统</option>
        </select>

        <div style={{
          display: "flex",
          flexWrap: "wrap",
          gap: 12,
          marginTop: 20
        }}>
          <button className="hg-button hg-button--primary">
            保存设置
          </button>

          <button className="hg-button hg-button--secondary">
            查看详情
          </button>

          <button className="hg-button hg-button--accent">
            开始生成
          </button>

          <button className="hg-button hg-button--ai">
            AI 智能推荐
          </button>
        </div>

        <div style={{ marginTop: 20 }}>
          <input
            className="hg-input"
            placeholder="请输入搜索内容"
          />
        </div>

        <div style={{
          display: "flex",
          gap: 8,
          marginTop: 20
        }}>
          <span className="hg-tag hg-tag--info">
            进行中
          </span>
          <span className="hg-tag hg-tag--ai">
            AI 生成
          </span>
          <span className="hg-tag hg-tag--success">
            已完成
          </span>
        </div>

        <div className="hg-progress" style={{ marginTop: 24 }}>
          <div
            className="hg-progress__bar"
            style={{ width: "68%" }}
          />
        </div>
      </div>
    </main>
  );
}
```

在 `src/App.jsx` 中：

```jsx
import { ThemeProvider } from "./theme/ThemeProvider";
import ThemeDemo from "./components/ThemeDemo";

export default function App() {
  return (
    <ThemeProvider>
      <ThemeDemo />
    </ThemeProvider>
  );
}
```

## 5. 绑定已有组件库（仅在项目已使用时）

若项目已使用支持主题 token 的 Ant Design，在根 `ConfigProvider` 中从同一主题源映射主色、信息、成功、警告、危险、背景和文字，并按实际版本同步算法、组件状态及 ProLayout。不要在 `ConfigProvider` 再定义独立 HEX；此例不授权为 MLC_React 或其他项目引入组件库。
