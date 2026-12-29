# 生产方案更新（1.3.0）

生产速度已切换为 Agent Speed 风格的响应区间统计、历史参考估算、三秒滑动窗口和完成校正。以下是此前 IPC 验证记录，仅作研究留档；IPC 不再参与生产速度显示。

# 桌面事件源接入验证（2026-11-30）

## 已验证路径

当前桌面端 `codex app-server --analytics-default-enabled` 使用 stdio，无可供旁路订阅的 TCP/Unix App Server 监听端点。另起 App Server 不能观察它正在执行的任务。

桌面和编辑器之间另有用户级 IPC：`$CODEX_HOME/ipc/ipc.sock`。已通过真实 socket 完成 initialize、以独立 monitor clientType 注册、发送 `thread-stream-following-changed`（version 1）跟随请求。收到 `thread-stream-state-changed`（version 11）的快照及 `latestTokenUsageInfo` 用量补丁。只跟随执行中/等待输入会话，不请求恢复、发起任务、审批或更改 owner。

## 不能承诺的能力

验证期间收到分批用量，没有连续文本增量。不能因为连接成功就宣称实现实时分词、200ms 生成速度或完整推理 token 速度。当前实现只计算相邻用量事件的输出计数差/接收时间差，包含工具等待。输入、缓存输入和 reasoningOutputTokens 不额外累加，以免重复计算 outputTokens 的子集。

要真正随生成输出刷新，仍需桌面端提供可订阅的文本流，或将任务改由我们管理的 App Server 执行。当前版本未更改用户工作流程。

## 实现边界

- 非公开 IPC 协议，显式校验版本，版本变化时降级为日志读取。
- 当前用户拥有的 Unix socket；没有 TCP 服务、代理劫持或 Codex 安装文件修改。
- 快照后台解析后立即丢弃，运行时只保留会话 ID、revision、用量计数及时间，不保存或上传正文。
- 重复修订忽略，修订缺口重新请求快照；重新订阅不把历史计数记成新消耗。
- 断线清空数据，2 秒尝试重连；无新速度 3 秒后显示等待，不能继续把旧速度用于高频动画。
- 文件事件及 5 秒轮询保留为兜底，日志来源在悬停提示中说明。

## 检查

`./scripts/test.sh` 覆盖文件与 socket 集成；`--window-check` 不连接桌面 IPC；`--stream-check` 临时只读订阅真实桌面通道，最多 45 秒后自行退出，只输出快照是否成功和用量事件数量。没有新用量时事件计数为 0，不视为逐 token 验证通过。

1.2.1 修复：订阅快照的累计输出计数作为基线，第一笔新增用量即可出值；重复修订快照不清空有效速度。统计口径为通知间隔均速（含工具等待），不能代表模型生成 tok/s；无增量数据仍无法提前产生速度。
