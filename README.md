# Agent Signal

原生 macOS 多 AI Agent 实时测速仪表盘、桌面悬浮仪表与多会话信号灯（SwiftUI + AppKit，Swift 5，macOS 13.0+，无第三方运行时）。

[![Release](https://img.shields.io/github/v/release/DesperadoHeart/agent-signal?style=flat-square)](https://github.com/DesperadoHeart/agent-signal/releases/latest)
![Platform](https://img.shields.io/badge/macOS-13.0%2B-blue?style=flat-square)
![Arch](https://img.shields.io/badge/Arch-arm64%20%7C%20x86__64-lightgrey?style=flat-square)

## 下载安装

前往 [Releases 页面](https://github.com/DesperadoHeart/agent-signal/releases/latest) 下载最新的 `Agent-Signal-2.2.1-macOS.zip`，解压后将 `Agent Signal.app` 拖入「应用程序」目录。

本应用为本地 ad hoc 签名、未经 Apple 公证；首次打开若提示无法验证开发者，请在 **系统设置 → 隐私与安全性 → 仍要打开** 中放行。详细说明见 [INSTALL.zh-CN.md](INSTALL.zh-CN.md)。

## 核心特性（v2.2.1）

- **25 类只读 AI Agent 数据源**
  - 覆盖 Codex、Claude Code / Desktop、DSH、OpenCode、Gemini CLI、omp、Antigravity、WorkBuddy / WorkBuddy AI、ZCode、Kimi Code、Grok Build、Pi、OpenClaw、Hermes Agent、Factory Droid、Devin CLI、Qoder IDE / CLI、CodeBuddy Code、OpenBitFun、Command Code、千问 Go!、MiniMax Code。
  - SQLite 严格只读打开；不调用模型、不读取 `auth.json`、不上传对话正文。
- **顶部菜单栏实时速度环**
  - 左侧下方开口 270° 圆形速度进度环（随热度渐变），右侧实时显示总输出速度。
  - 全局统一 `tok/s` 格式：无速度显示 `0`（不使用 `--`），`< 10` 保留 1 位小数，`≥ 10` 显示整数，`k` / `M` 自动缩写。
- **「棱镜流光」毛玻璃仪表盘**
  - 深浅色自适应高斯模糊与玻璃组件体系（面板、图表、分段标签、按钮、历史窗口、排行榜、分享工坊与设置窗口）。
  - 极简无指针清新码表，动画严格收敛于内圆范围，随主题与深浅色自适应。
  - 近 1 分钟平滑速度曲线（支持悬停探针）、7 维性能评分（基准 1,000）与实时花费估算。
- **7 种桌面悬浮窗（含尺寸调节、实时预览、伴侣角色与街球唱跳）**
  - `LED 仪表`、`指针转速表`、`能量液球`、`反应堆`、`极简圆环`、`伴侣角色`、`街球唱跳`，支持多开、**96–320 px 自由缩放**（预设 小/默认/大/超大，中心锚定不跳动）、深浅色同步。
  - 设置页内置顶部动态 **效果预览栏** 与可点击样式预览网格，并附完整中文样式说明。
  - **伴侣角色（AI 娘）**：支持按需从 `zoefix/agent-speed` 的 `characters` Release 拉取 17 位 AI 娘目录与角色包（不内置第三方插画，严格校验文件大小与 SHA-256，保留 `genderswapai.com` 画师署名链接）；**≥ 20 tok/s 即刻激活特效**，完整对齐 Agent Speed §5/§6/§8（5 档姿势预加载、脚底锚定缩放、56→140+ BPM 律动与动作池、表情贴片、96 灯珠进度环 + 彗星 + 环绕光点 + 前后双层粒子）。
  - **街球唱跳**：原创简约动效风格 4 拍 **穿裆运球** 动画（3 层前后腿遮挡、统一五官与蓬松中分发型、速度驱动残影与舞台背景）。
- **独立「特效」设置页**
  - 特效强度（关闭 / 柔和 / 标准 / 热血全开，系统开启「减弱动态效果」时自动钳制为柔和）、回应完成脉冲、破纪录金色庆祝、9 秒全链路 **预览特效**、红线速度与 5 档阈值条、9 套内置主题 + **自定义主题编辑器**。
- **内置 GitHub Release 自动检查更新与一键更新**
  - 设置 →「关于与诊断」显示项目版本号与构建号，有新版本时侧边栏及版本行自动显示**小红点提示**，支持一键下载、SHA-256 校验、签名验证、原子替换并自动重启。
- **多会话红绿灯（信号灯）**
  - 直接复用当前监控协调器的统一数据链路接入所有已启用 Agent（已移除旧版 Codex 索引残留）。
  - 支持横向 / 竖向排列、仅灯模式、标题开关、置顶、跨桌面、50%–500% 缩放与独立切灯提示音。
- **历史统计、分享战绩与局域网 Feed**
  - 本地 `history.sqlite` 去重记录与 CSV 导出；
  - 1080×1350 分享战绩图生成；
  - 38 种货币与定价表换算、Antigravity 5h/7d 额度估算、默认关闭且仅限局域网私有 IP 的 HTTP JSON 数据流。

## 从源码构建

需要 macOS 与 Xcode Command Line Tools：

```sh
./scripts/test.sh
./scripts/build.sh
open "dist/Agent Signal.app"
```

构建产物：
- `dist/Agent Signal.app`（Universal `arm64` + `x86_64`，ad hoc 签名校验通过）
- `dist/Agent-Signal-2.2.1-macOS.zip`

## 常用检查命令

```sh
"dist/Agent Signal.app/Contents/MacOS/AgentSignal" --diagnose
"dist/Agent Signal.app/Contents/MacOS/AgentSignal" --window-check
"dist/Agent Signal.app/Contents/MacOS/AgentSignal" --render-preview .build/preview.png --multi --horizontal
```

## 目录结构

- `Sources/` — SwiftUI / AppKit 应用源码（仪表盘、解析引擎、悬浮窗、红绿灯、历史/设置/分享窗口等）
- `Resources/` — 应用图标源图与 `Info.plist`
- `Tests/` — 核心功能与指标格式化测试（`AgentSpeedFeatureTests.swift`）
- `scripts/` — 构建、图标生成与测试脚本
- `docs/` — 历史技术验证记录

## 声明

独立本地工具，仅依据公开指标规则与本地只读日志实现，未复制第三方源码，非 OpenAI 或任何模型厂商官方产品。
