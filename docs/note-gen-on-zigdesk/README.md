# note-gen on zigdesk

本专题文档回答四个连续问题：

1. **现在的 `zigdesk` 源码到底到了什么阶段？**
2. **基于这个现实，note-gen-like 产品该怎么设计？**
3. **设计确定后，产品该如何分阶段落地？**
4. **如何把落地计划转成可让大模型逐步执行的任务？**

## 文档清单

## 上位文档

在进入本专题前，建议优先阅读以下上位设计：

- `clawnote/docs/design/zigdesk-phase-1-tauri2-aligned-design.md`
- `clawnote/docs/design/zigdesk-phase-1-tauri2-aligned-tasks.md`
- `clawnote/docs/design/notegen-phase-2-on-zigdesk-design.md`
- `clawnote/docs/design/notegen-phase-2-on-zigdesk-tasks.md`

它们负责回答：

- `zigdesk` 作为 Tauri-2-like 底座下一阶段该如何收敛
- 基于该底座的 note-gen-like 产品该如何收敛

本专题文档则更偏：

- 基于当前源码现状的专题设计
- 产品原型的专题落地路径
- 逐步执行的任务卡与恢复上下文

- `planning/01-source-based-overall-plan.md`
  - 基于 `zigdesk` 当前源码的整体规划
  - 属于方向 1：先看清框架现状与可承载边界

- `design/02-technical-design.md`
  - 面向 note-gen-like 产品的技术设计
  - 定义分层、命令面、数据面、能力边界、风险与非目标

- `rollout/03-product-rollout-plan.md`
  - 基于设计得到的产品落地路线图
  - 属于方向 2：不是泛泛规划，而是围绕设计逐步兑现

- `tasks/04-llm-implementation-tasks.md`
  - 供后续大模型逐步执行的任务卡
  - 明确依赖、验收、改动边界与执行顺序

- `tasks/05-a2-a3-first-step-checklist.md`
  - 对当前仓库现实下的“第一步”做补充执行清单
  - 聚焦独立产品原型目录 + 最小启动链路

- `tasks/06-a2-a3-execution-checklist.md`
  - 面向实际执行时逐项勾选的打勾清单
  - 用于控制 A2 + A3 的实施范围与验收

- `tasks/07-implementation-progress-log.md`
  - 当前实际实现进度日志
  - 用于在会话/编辑器中断后恢复执行上下文

## 使用方式

建议阅读顺序：

1. 先读上位文档（阶段一 / 阶段二）
2. 再读本专题的 planning / design / rollout
3. 最后按 tasks 执行

不要跳过前两份文档直接做功能，否则很容易把当前 `zigdesk` 尚未产品化的部分误当作“已稳定能力”。
