# Agent Signal 2.0.0 — 安装与使用指南

原生 macOS 多 AI Agent 实时测速仪表盘、桌面悬浮仪表与多会话信号灯。
支持 **macOS 13.0+**，Universal 二进制（同时兼容 Apple Silicon 与 Intel）。独立本地辅助工具，非 OpenAI 或任何模型厂商官方产品。

---

## 一、安装

1. 从 [GitHub Releases](https://github.com/DesperadoHeart/agent-signal/releases/latest) 下载 `Agent-Signal-2.0.0-macOS.zip`。
2. 解压后，将 `Agent Signal.app` 拖入「应用程序」目录即可使用（无需 Xcode 或第三方运行环境）。
3. 首次打开若系统提示“无法验证开发者”：
   - 尝试打开一次后关闭弹窗；
   - 前往 **系统设置 → 隐私与安全性**，在底部点击 **仍要打开**。
4. 本应用仅使用本地 ad hoc 签名，未经 Apple 公证；不需要关闭 Gatekeeper。公司托管设备可能需要管理员许可。

---

## 二、菜单栏与主面板

- 启动后常驻顶部菜单栏，**左侧为下方开口的 270° 圆形速度进度环**，右侧实时显示总输出速度。
- 速度显示规则全应用统一（菜单栏、面板码表、悬浮窗、排行榜与分享图一致）：
  - 无速度或待机显示 **`0`**（不使用 `--`）；
  - `< 10 tok/s` 保留 **1 位小数**（如 `4.7`）；
  - `≥ 10 tok/s` 显示 **整数**（如 `42`、`245`）；
  - 达到万级/百万级时自动使用 `k` / `M` 缩写。
- **左键点击**菜单栏展开「棱镜流光」毛玻璃仪表盘：
  - 极简无指针清新码表 + 居中轻量主题动效（深/浅色自动适配）；
  - 近 1 分钟速度曲线（支持悬停查看具体数值）；
  - 7 维性能评分、实时花费、活跃会话与多源监控排行榜。
- **右键点击**菜单栏打开快捷菜单（悬浮窗开关、红绿灯窗口、历史统计、分享战绩、设置、退出）。

---

## 三、桌面悬浮窗与多会话红绿灯

- **桌面悬浮窗**：提供 6 种样式（`LED 仪表`、`指针转速表`、`能量液球`、`反应堆`、`极简圆环`、`伴侣角色`），支持多开、自由缩放、指标切换及深浅色自适应动效。菜单栏按钮或快捷键支持一键开关。
- **多会话信号灯（红绿灯）**：
  - 统一从当前面板监控数据获取所有已启用 Agent 的会话状态与速度，不再依赖旧版 Codex 索引文件；
  - 执行中显示黄灯、等待操作/中断显示红灯、完成显示绿灯；
  - 支持横向/竖向排列、仅灯模式、标题开关、置顶、跨桌面、50%–500% 缩放及独立提示音。

---

## 四、数据源、隐私与卸载

- 支持 **25 类本地只读 AI Agent 数据源**（Codex、Claude Code/Desktop、DSH、OpenCode、Gemini CLI、omp、Antigravity、WorkBuddy/WorkBuddy AI、ZCode、Kimi Code、Grok Build、Pi、OpenClaw、Hermes Agent、Factory Droid、Devin CLI、Qoder IDE/CLI、CodeBuddy Code、OpenBitFun、Command Code、千问 Go!、MiniMax Code）。
- 仅在本地只读读取会话与用量数据，**不调用模型、不上传对话正文、不读取 `auth.json`、不修改任何 Agent 数据库**。
- 无需辅助功能或屏幕录制权限。
- 局域网 HTTP Feed 与汇率同步默认按需开启（汇率同步受网络开关控制；LAN Feed 仅限私有局域网 IP）。
- **卸载**：将 `Agent Signal.app` 移到废纸篓即可。如需清理偏好设置，可执行：

```sh
defaults delete local.agentsignal.desktop
```

> 本地日志与 SQLite 结构并非各厂商公开稳定 API，客户端大版本升级后可能需要适配。
