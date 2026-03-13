# 基于 zigdesk 当前源码的整体规划（方向 1）

## 1. 文档目的

本文件不是理想化愿景，而是基于 `E:\vscode\clawnote-dev\zigdesk` 当前源码现状，回答两个问题：

1. `zigdesk` 现在能真实承载什么？
2. 要用它做一个 `note-gen` 风格产品，合理的起步边界是什么？

---

## 2. 盘点范围与依据

本规划主要依据以下源码与仓库结构：

- `README.md`
- `build.zig`
- `examples/README.md`
- `examples/hello/README.md`
- `examples/hello/src-zig/main.zig`
- `packages/zigdesk-foundation/src/root.zig`
- `packages/zigdesk-runtime/src/root.zig`
- `packages/zigdesk-runtime-native/src/root.zig`
- `packages/zigdesk-runtime-native/src/windows/runtime.zig`
- `packages/zigdesk-authority/src/root.zig`
- `packages/zigdesk-authority/src/scope.zig`
- `packages/zigdesk-core/src/app/app.zig`
- `packages/zigdesk-cli/src/main.zig`
- `packages/zigdesk-cli/src/dev.zig`
- `packages/zigdesk-cli/src/init.zig`
- `packages/zigdesk-bundler/src/bundle.zig`
- `packages/zigdesk-plugins/src/root.zig`
- `packages/zigdesk-plugins/src/fs.zig`
- `packages/zigdesk-plugins/src/store.zig`
- `packages/zigdesk-plugins/src/sql.zig`
- `packages/zigdesk-plugins/src/http.zig`
- `web/packages/api/src/index.ts`

---

## 3. 当前源码现状结论

### 3.1 总体判断

`zigdesk` 当前不是“只有想法的空仓库”，也不是“已经可直接承载完整 note-gen 的成熟框架”。

更准确的判断是：

> `zigdesk` 已具备 **框架内核 + 最小应用链路 + Windows 原生运行时真实进展**，但离“稳定承载复杂桌面产品”仍差一层**产品化硬化**。

---

### 3.2 已经相对扎实的部分

#### A. foundation 基础设施层已不是占位

证据：`packages/zigdesk-foundation/src/root.zig`

可见已经有：

- 错误模型与错误映射
- envelope/contracts
- logger / sink / trace
- validator / validation rules

这意味着：

- 框架级错误语义已经有基础
- 后续产品命令和宿主错误可以统一落到结构化错误上
- 配置校验、输入校验有现成承接点

#### B. core 主链路已成形

证据：`packages/zigdesk-core/src/app/app.zig`

`App` / `AppBuilder` 已把以下关键部件接起来：

- manifest
- runtime
- authority
- command registry
- window registry
- state container
- event bus
- channel hub
- plugin manager

并且 `ipc -> authority -> command handler -> response/event/channel` 的主通路已经存在。

这意味着：

- 后续做产品时，没必要再发散式补“桌面框架概念设计”
- 重点应转向：真实 runtime、插件真实性、产品命令面

#### C. authority 已进入“可用骨架”阶段

证据：

- `packages/zigdesk-authority/src/root.zig`
- `packages/zigdesk-authority/src/scope.zig`

已支持：

- capability 匹配
- permission 解析
- scoped arg 提取
- path/url/connection/storeName 四类 scope 匹配
- 对 payload 缺失、类型不符、非法 JSON 的拒绝

这说明：

- `zigdesk` 的安全模型已经不只是“能不能调命令”，而是开始进入“命令参数值是否越界”的阶段
- 这对未来做文件系统、HTTP、store 等能力非常关键

#### D. codegen/cli/bundler 已能串起最小工作流

证据：

- `packages/zigdesk-codegen/src/root.zig`
- `packages/zigdesk-cli/src/main.zig`
- `packages/zigdesk-cli/src/init.zig`
- `packages/zigdesk-cli/src/dev.zig`
- `packages/zigdesk-bundler/src/bundle.zig`

当前已经具备：

- manifest/security 解析与 resolved outputs 生成
- `zigdesk init`
- `zigdesk info`
- `zigdesk doctor`
- `zigdesk dev`
- `zigdesk build`
- `zigdesk bundle`
- `zigdesk plugin new`

但同时要注意：

- `dev` 明确写着 `host-run pending -> external launcher wiring is not implemented yet`
- bundler 仍有 `app-host-placeholder.txt`、placeholder updater metadata

结论：

- 工作流有了
- 但距离真正产品开发体验仍差最后一公里

#### E. Windows native runtime 有真实进展，不再只是 mock

证据：

- `packages/zigdesk-runtime-native/src/root.zig`
- `packages/zigdesk-runtime-native/src/windows/runtime.zig`
- `examples/windows-native-smoke/`
- `examples/hello/src-zig/main.zig`
- `build.zig`

从源码和 smoke example 可以确认：

- Windows runtime 是当前主实现方向
- 已存在真实 WebView2 / native 窗口相关路径
- 已有 hello/dev smoke 与 windows-native-smoke 的专门运行入口

因此不能再把它视为“纯文档阶段”。

---

### 3.3 已有但仍偏最小/半成品的部分

#### A. runtime contracts 很清楚，但 runtime 本身仍是“接口 + native 实现分离”

证据：`packages/zigdesk-runtime/src/root.zig`

`zigdesk-runtime` 当前更像抽象层与 bootstrap contract 层，真正落地能力依赖 `runtime-native`。

这意味着：

- 设计层面是健康的
- 但跨平台完成度不能高估

#### B. Web SDK 可用，但仍是最小骨架

证据：`web/packages/api/src/index.ts`

当前已具备：

- `invoke`
- `emit`
- `listen`
- `once`
- `createChannel`
- `getCurrentWindow`
- host dispatch 回流

但它仍然是最小 SDK，不是成熟产品 API 层。

#### C. 插件层“有广度”，但真实性不均衡

证据：`packages/zigdesk-plugins/src/root.zig`

可见已导出首批 P0 插件：

- `app`
- `window`
- `event`
- `fs`
- `dialog`
- `store`
- `sql`
- `http`
- `opener`
- `os`

但具体成熟度不一致：

- `fs.zig`：已经是比较真实的本地文件读写目录流
- `store.zig`：基于 JSON 文件，足够支撑设置/轻量状态
- `sql.zig`：明显是 mock state，不是正式 SQLite 集成
- `http.zig`：明显是 mock/echo 型实现，不是正式网络层

结论：

- 不应把“插件名字已经存在”误判为“产品可直接依赖”
- 当前可直接依赖的优先是 `fs/store/app/window/event`

---

### 3.4 当前不适合直接作为 note-gen 核心依赖的部分

#### A. SQL 还不能承诺为正式数据层

证据：`packages/zigdesk-plugins/src/sql.zig`

`sql.open/query/execute/close` 目前维护的是内存态 mock 连接信息，而不是实际数据库驱动。

因此：

- 不能把“本地 SQLite 正式可用”当作当前前提
- note-gen MVP 不应以 SQL 为第一主存储

#### B. HTTP 还不能承诺为正式联网层

证据：`packages/zigdesk-plugins/src/http.zig`

它当前要么返回 mock response，要么回显请求信息。

因此：

- AI 联网、模型 API 调用、同步服务都不该进入第一阶段主路径

#### C. CLI 的 dev/build/bundle 已经存在，但未完全产品化

证据：

- `packages/zigdesk-cli/src/dev.zig`
- `packages/zigdesk-bundler/src/bundle.zig`

存在明显提示：

- host-run 还未打通成完整开发体验
- bundle/updater 仍含 placeholder

因此：

- 现阶段更适合做“受控验证 + 小步前进”
- 不适合在第一轮就设计复杂发行链路

---

## 4. 对 note-gen-like 产品的现实判断

### 4.1 能安全规划的产品范围

基于当前 `zigdesk` 状态，可以安全规划的第一阶段范围是：

- 单窗口桌面应用
- 本地工作区选择与记忆
- Markdown 笔记列表/打开/保存
- 基础设置持久化
- 事件回流与最小应用元信息展示
- 以文件系统为主的数据面

### 4.2 不能在第一阶段默认承诺的范围

以下能力应明确延后：

- 真正可生产使用的 SQLite 主数据层
- 真正可生产使用的 HTTP / AI API 调用
- RAG / embedding / 向量索引
- MCP / Skills / 自动化代理体系
- 同步与多端
- 完整更新器与正式分发
- 多窗口复杂工作流

---

## 5. 规划原则

### 原则 1：先做“可承载产品的 zigdesk”，再做“完整 note-gen”

当前 `zigdesk` 最需要的不是继续横向发明能力名词，而是把已有骨架做真、做稳。

### 原则 2：产品不要直接暴露框架级通用插件命令

对于 note-gen 核心能力，不建议让前端直接到处调用通用 `fs.*` / `store.*`。

更合理的做法是：

- 在宿主层建立产品域命令
- 由产品域命令内部再调用框架能力

这样可以：

- 降低前端与底层插件的耦合
- 把安全边界落到产品语义层
- 让未来替换实现（例如 SQL 真落地）更容易

### 原则 3：MVP 必须以文件系统为主存储

因为当前 `fs` 比 `sql` 更真实。

因此第一阶段建议：

- 笔记正文：文件系统
- 设置：store JSON
- 索引：先做轻量内存索引 / 文件扫描索引

### 原则 4：把“AI 能力”从 MVP 核心路径中拆出去

最终目标可以是 note-gen-like，但第一阶段先做：

- 笔记工作台
- 本地优先
- 清晰的域模型与命令面

AI 相关能力放在后续阶段接入。

---

## 6. 推荐文档与实施顺序

### 第一步：源码级整体规划（本文件）

目的：先让后续所有实现都站在正确现实上。

### 第二步：技术设计

回答：

- 产品域怎么分层
- 宿主层和前端怎么划边界
- 命令/事件/数据面怎么设计
- 哪些框架能力直接用，哪些要包一层产品命令

### 第三步：产品落地规划

回答：

- 先做哪些功能
- 哪些功能必须以前置框架改造为前提
- 每个阶段的验收是什么

### 第四步：LLM tasks

回答：

- 用什么顺序让大模型逐步做
- 每一步改哪些目录
- 每一步的完成证据是什么

---

## 7. 总体规划结论

### 最重要的结论

`zigdesk` 当前最适合承载的是：

> 一个 **单窗口、本地优先、文件系统驱动、设置可持久化、为后续 AI 功能预留接口** 的 note-gen-like MVP。

而不是立刻承载完整的：

- AI 对话
- RAG
- 联网同步
- 多窗口复杂协作
- 插件生态
- 更新分发体系

### 因此，本专题后续设计将采取如下策略

1. 用 `zigdesk` 做一个**可闭环的笔记工作台 MVP**
2. 尽量只依赖当前较真实的 `fs/store/app/window/event`
3. 通过产品域命令隔离对底层插件与未来存储实现的耦合
4. 把 AI / 网络 / SQL 相关能力全部放进后续阶段路线图

这不是保守，而是当前源码现实下最稳的推进方式。
