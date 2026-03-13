# note-gen on zigdesk 技术设计

## 1. 设计目标

基于当前 `zigdesk`，设计一个可逐步演进为 `note-gen` 风格产品的桌面应用架构。

本设计追求三件事：

1. **先跑通本地优先笔记闭环**
2. **把产品域与框架域清楚分离**
3. **为后续 AI/联网/数据库升级预留替换面**

---

## 2. 非目标

当前设计明确不把以下内容放入第一阶段硬目标：

- 完整 AI 对话与模型 API 接入
- 完整 RAG / embedding / vector store
- 正式 SQLite 主数据层
- 正式同步系统
- 多窗口复杂编排
- 完整 updater / release pipeline

---

## 3. 设计总览

## 3.1 分层原则

整体分为五层：

1. **Product UI Layer**
2. **Product Web Application Layer**
3. **Product Host Command Layer**
4. **zigdesk Framework Layer**
5. **Native Runtime / Packaging Layer**

对应关系如下：

```text
Svelte/TS UI
  -> note domain services (frontend state)
    -> product host commands/events
      -> zigdesk core + authority + plugins
        -> windows runtime / bundler / cli
```

---

## 4. 前后端边界

## 4.1 前端不直接承担“桌面能力语义”

前端负责：

- 页面与交互
- 编辑状态
- 当前工作区、当前笔记、筛选与搜索状态
- 调用产品域命令

前端不应直接承担：

- 原始文件系统路径拼装
- 原始权限边界判断
- store 文件名规范
- 将来 SQL/HTTP 的底层细节

---

## 4.2 宿主层应提供产品域命令，而不是只暴露底层插件命令

### 不推荐

前端直接散落调用：

- `fs.readDir`
- `fs.readTextFile`
- `fs.writeTextFile`
- `store.get`
- `store.set`

### 推荐

宿主层统一提供产品语义命令，例如：

- `workspace.selectRoot`
- `workspace.getCurrent`
- `notes.list`
- `notes.read`
- `notes.save`
- `notes.rename`
- `notes.delete`
- `settings.get`
- `settings.set`
- `search.query`

底层 `fs/store` 仅作为宿主实现细节。

这样做的意义：

- 产品语义稳定
- 前端不与底层插件耦死
- 未来从文件索引迁移到 SQLite/全文索引时，前端接口不需要大改

---

## 5. 产品域模型

## 5.1 核心实体

### Workspace

表示当前打开的笔记根目录。

建议字段：

- `rootPath`
- `displayName`
- `openedAt`

### NoteSummary

列表页展示的轻量信息。

建议字段：

- `id`
- `path`
- `title`
- `updatedAt`
- `tags`
- `excerpt`

### NoteDocument

编辑器读取的完整文档。

建议字段：

- `id`
- `path`
- `title`
- `body`
- `frontmatter`
- `updatedAt`

### AppSettings

建议字段：

- `recentWorkspaces`
- `theme`
- `editor`
- `search`
- `experimental`

---

## 5.2 数据来源设计

### 第一阶段

- `Workspace`：由用户选择的本地目录
- `NoteDocument`：Markdown 文件系统
- `AppSettings`：`store` JSON 文件
- `Search`：轻量内存/扫描索引

### 后续阶段

- `Search` 可升级为 SQLite / FTS / 向量索引
- `Conversation` / `AIJob` / `Embedding` 后续新增

---

## 6. 模块拆分设计

建议最终按产品域拆为以下模块。

## 6.1 Frontend 模块

### app-shell

负责：

- 整体布局
- 左侧导航 / 文件树 / 编辑区域 / 设置页入口

### workspace module

负责：

- 选择工作区
- 展示当前工作区
- 最近工作区列表

### notes module

负责：

- 列表
- 打开
- 编辑
- 保存
- 新建/重命名/删除

### search module

负责：

- 查询输入
- 结果展示
- 与当前列表联动

### settings module

负责：

- 主题
- 编辑器偏好
- 工作区偏好

---

## 6.2 Host 模块

### workspace service

负责：

- 记录当前工作区
- 校验根目录合法性
- 为 notes/search 提供工作区上下文

### note repository

负责：

- 遍历 Markdown 文件
- 读写正文
- 基础 frontmatter 处理

### settings repository

负责：

- 对 `store` 做产品语义封装

### search service

第一阶段职责：

- 基于文件扫描/缓存提供标题与内容的简单搜索

后续职责：

- 替换为更强索引方案

### event bridge

负责：

- `workspace.changed`
- `notes.changed`
- `search.rebuilt`
- `settings.changed`

---

## 7. 命令面设计

## 7.1 第一阶段必须有的命令

### Workspace

- `workspace.selectRoot`
- `workspace.getCurrent`
- `workspace.listRecent`

### Notes

- `notes.list`
- `notes.read`
- `notes.create`
- `notes.save`
- `notes.rename`
- `notes.delete`

### Search

- `search.query`
- `search.rebuild`

### Settings

- `settings.get`
- `settings.set`

### App shell

- `app.getMetadata`（直接复用）
- `window.getCurrent`（直接复用）

---

## 7.2 命令实现原则

每个产品命令都应满足：

- 输入 payload 明确
- 输出结构固定
- 内部可调用框架插件，但不向前端泄露底层细节
- 错误统一映射为结构化错误

示例：

```text
notes.save
  input: { path, body, title? }
  inner: validate -> workspace guard -> fs.writeTextFile
  output: { saved: true, updatedAt }
```

---

## 8. 事件面设计

建议第一阶段定义的事件：

- `workspace.changed`
- `notes.index.updated`
- `notes.document.saved`
- `settings.changed`

用途：

- 前端状态同步
- 列表刷新
- 设置页回显

不建议第一阶段引入过多复杂 event taxonomy。

---

## 9. 安全边界设计

## 9.1 为什么不能只靠前端约束

当前 `authority` 已支持 scoped arg 和 payload 级别校验，因此安全边界必须继续落在宿主侧，而不是“前端自己别乱传路径”。

---

## 9.2 产品侧安全策略

### 策略 A：核心产品流程不暴露原始 `fs.*` 给 UI

前端只调用产品域命令。

### 策略 B：所有笔记文件操作都经过工作区守卫

工作区守卫负责：

- 当前是否已选择 workspace
- 路径是否位于 workspace root 下
- 是否是允许的文件类型（如 `.md`）

### 策略 C：设置存储隔离命名空间

建议统一 store 名称，例如：

- `app-settings`
- `recent-workspaces`

### 策略 D：为后续 authority 强化预留映射

即使当前某些动态范围还不能优雅落到静态权限文件中，也应保持：

- payload 结构稳定
- scoped arg 字段名称稳定
- future authority integration 可逐步替换实现

---

## 10. 前端技术建议

推荐：

- `Svelte + TypeScript`
- 保持 UI 与宿主交互走 `@zigdesk/api`

理由：

- 已有外部文档明确评估过 `note-gen -> Svelte + Zig + WebView` 的可行性
- `zigdesk init` 已支持 `svelte-ts`
- 对于快速构建桌面 UI 壳层和状态联动更高效

这不是强约束，但作为当前默认设计最合理。

---

## 11. 存储设计

## 11.1 第一阶段存储

### 笔记正文

- 文件系统中的 Markdown 文件

### 应用设置

- `store` JSON

### 索引

- 内存缓存 + 按需重建

---

## 11.2 第二阶段可替换点

将来可逐步替换：

- `search service` -> SQLite/FTS
- `ai cache` -> SQLite/文件缓存
- `remote sync queue` -> 正式数据库层

但替换应发生在宿主服务层，不应影响前端命令协议。

---

## 12. 运行与打包设计边界

当前设计默认：

- 主开发平台：Windows
- 主验证路径：`examples/hello` 同类最小应用链路

在 `zigdesk` 进一步产品化前，不把以下内容视作设计闭环的一部分：

- 正式安装包
- 正式更新器
- 跨平台统一运行时完成度

---

## 13. 风险与缓解

### 风险 1：runtime 真实能力仍主要集中在 Windows

缓解：

- 第一阶段只承诺 Windows 开发验证

### 风险 2：SQL/HTTP 插件仍偏 mock

缓解：

- 第一阶段完全不将其作为主依赖

### 风险 3：CLI dev 链路尚未完全产品化

缓解：

- 先围绕最小 smoke / example 方式验证
- 产品文档与任务中把“dev host launcher 打通”单独列为框架前置任务

### 风险 4：仓库内缺少同步更新的 docs

缓解：

- 本次补齐 `zigdesk/docs`
- 后续每个阶段完成后回写专题文档

---

## 14. 设计结论

当前最合理的技术设计不是“直接复刻完整 note-gen”，而是：

> 用 `zigdesk` 先承载一个 **产品域命令清晰、文件系统驱动、Svelte 前端、单窗口、本地优先** 的笔记工作台。

并通过清晰的宿主服务层，为后续的：

- SQL 升级
- HTTP/AI 接入
- RAG 与同步
- 多窗口与复杂桌面能力

预留演进面。
