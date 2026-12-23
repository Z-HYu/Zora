---
name: zora-self-management
description: 查看 Zora 运行状态，按最后更新时间统计和清理本机历史对话。清理前须审批，不影响长期记忆和用户文件。
license: MIT
compatibility: macos, windows, linux
allowed-tools: zora.status zora.history.preview zora.history.delete
metadata:
  display-name: Zora 自管理
  version: "1.0.0"
  author: zora
  triggers: "历史对话, 历史会话, 聊天记录, 对话记录, 历史聊天, 聊天历史, 会话记录, 对话历史, 会话历史, Zora 状态, Zora状态, 运行状态, 自检, 对话, 会话"
---

# Zora 自管理

- “查看 Zora 状态”显示本机对话、待审批任务和技能数量。
- “统计 30 天前的历史对话”按最后更新时间筛选，只返回统计信息。
- “清理 1 个月前的历史对话”先预览，再由用户确认是否永久删除。一个月按本地日历计算。
- 缺少明确期限时，请用户补充。当前对话、运行中或已暂停的任务、有待审批或未完成工具调用的对话都不参与清理。
- 重启前中断且此后没有新活动的对话会在预览和审批中单独列出数量。仅在本次审批通过后清理。
- 仅处理审批时确定的对话。期间变更的对话跳过。拒绝后停止，不能改用命令行、文件工具或记忆删除。
- 保留独立记忆、审计记录及用户文件。以本机工具报告的实际结果为准。
