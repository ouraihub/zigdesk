# zigdesk Docs

当前 `zigdesk` 仓库已经不再只是 `M0-01` 的空骨架，但仓库内文档仍然缺失，很多说明还停留在外部 `clawnote/docs`。

本目录用于沉淀：

- 基于源码现状的规划文档
- 面向产品落地的技术设计文档
- 分阶段落地路线图
- 可指导大模型逐步执行的任务文档
- 面向框架使用者的上手与追踪文档

## 框架使用入口

如果你不是先看 note-gen 专题，而是想知道“zigdesk 框架怎么用”，先看：

1. `framework/01-using-zigdesk.md`
2. `framework/02-trace-propagation.md`
3. `framework/03-mes-backend-log-alignment.md`
4. `../web/packages/api/README.md`

## 当前专题

### note-gen on zigdesk

目标：以 `zigdesk` 作为桌面宿主框架，逐步承载一个 `note-gen` 风格的本地优先桌面产品。

上位设计入口（位于外部设计文档目录）：

1. `clawnote/docs/design/zigdesk-phase-1-tauri2-aligned-design.md`
2. `clawnote/docs/design/zigdesk-phase-1-tauri2-aligned-tasks.md`
3. `clawnote/docs/design/notegen-phase-2-on-zigdesk-design.md`
4. `clawnote/docs/design/notegen-phase-2-on-zigdesk-tasks.md`

说明：

- 上述 4 份文档用于回答“阶段一底座如何收敛、阶段二产品如何收敛”的更高层问题。
- 本目录下的 `note-gen-on-zigdesk/*` 更偏当前产品专题的源码现实、专题设计与执行细节。

建议阅读顺序：

1. `clawnote/docs/design/zigdesk-phase-1-tauri2-aligned-design.md`
2. `clawnote/docs/design/notegen-phase-2-on-zigdesk-design.md`
3. `note-gen-on-zigdesk/planning/01-source-based-overall-plan.md`
4. `note-gen-on-zigdesk/design/02-technical-design.md`
5. `note-gen-on-zigdesk/rollout/03-product-rollout-plan.md`
6. `note-gen-on-zigdesk/tasks/04-llm-implementation-tasks.md`

### Oh My OpenCode 教程

目标：为仓库内使用 OpenCode / oh-my-opencode 的用户提供一份偏实战的中文教程，重点覆盖 agent 分工、高级使用方式、工作模式和配置路径。

入口文档：

1. `oh my opencode 教程/README.md`

## 目录结构

```text
docs/
  README.md
  framework/
    01-using-zigdesk.md
    02-trace-propagation.md
    03-mes-backend-log-alignment.md
  oh my opencode 教程/
    README.md
  note-gen-on-zigdesk/
    README.md
    planning/
    design/
    rollout/
    tasks/
```
