# zigdesk 对齐 MES.backend 日志输出的设计说明

这份文档回答的问题不是“zigdesk 该不该照抄 MES.backend 的日志实现”，而是：

> 如果目标是让 zigdesk 具备和 `MES.backend` 接近的**运维可读性**，应该调什么，不应该动什么？

结论先说：

- `MES.backend` 当前的可见优势，主要是**统一的人类可读文本格式**，不是更强的日志底座。
- `zigdesk` 当前的可见短板，主要是**缺少一个统一的 operator-facing 呈现约定**，不是缺少结构化日志能力。
- 所以 zigdesk 应该做的是：**保留结构化 `LogRecord` 作为真源，在控制台/文件的“呈现层”补齐 MES 风格的可读性**，而不是把现有 logger 重写成字符串拼接系统。

---

## 1. 这次分析基于什么

本结论基于两边源码，而不是 README 想象：

- `MES.backend/src/MES.API/Program.cs`
- `MES.backend/src/MES.API/Extensions/ApplicationServiceExtensions.cs`
- `MES.backend/src/MES.API/Middleware/TraceMiddleware.cs`
- `MES.backend/src/MES.API/Filters/AutoTraceFilter.cs`
- `MES.backend/src/MES.API/Filters/OpLogFilter.cs`
- `MES.backend/src/MES.Core/Utils/TraceManager.cs`
- `MES.backend/src/MES.Core/Utils/SimpleTraceLogger.cs`
- `MES.backend/src/MES.Core/Extensions/TraceExtensions.cs`
- `MES.backend/src/MES.Core/Diagnostics/SqlDiagnosticListener.cs`
- `MES.backend/src/MES.Infrastructure/UnitOfWork/UnitOfWork.cs`
- `zigdesk/packages/zigdesk-foundation/src/logging/*`
- `zigdesk/packages/zigdesk-core/src/app/app.zig`
- `zigdesk/packages/zigdesk-authority/src/logger.zig`
- `zigdesk/docs/framework/02-trace-propagation.md`

---

## 2. MES.backend 当前到底有什么日志设计

`MES.backend` 不是“一个日志系统”，而是四层东西叠在一起：

1. **Serilog 输出层**
   - 控制台模板：`[{Timestamp:HH:mm:ss} {Level:u3}] {Message:lj}{NewLine}{Exception}`
   - 文件模板：`[{Timestamp:yyyy-MM-dd HH:mm:ss.fff zzz} {Level:u3}] {Message:lj}{NewLine}{Exception}`
   - 输出目标：控制台 + `logs/log-.txt`

2. **TraceMiddleware / AutoTraceFilter / SimpleTraceLogger 组成的追踪层**
   - Controller 入口/出口/异常日志
   - Service/Repository 入口/出口/异常日志
   - `ME/RT/BT/ET` 这种 Java 风格性能追踪日志

3. **SQL 诊断日志层**
   - `SqlDiagnosticListener` 监听 `SqlClientDiagnosticListener`
   - 输出 `SQL_START` / `SQL_END` / `SQL_ERROR`

4. **操作审计层（不是控制台日志）**
   - `OpLogFilter -> IOpLogService -> IOpLogRepository`
   - 把请求/响应/用户/IP/浏览器/耗时等写进数据库

这四层里，真正直接映射到“控制台看起来像什么”的，是前 3 层；第 4 层是审计，不是 operator console/file log。

---

## 3. MES.backend 的日志长相，按代码拆开看

### 3.1 Serilog 外层模板

所有应用日志外面先套一层：

```text
[17:51:04 INF] Building application...
```

当前环境里我实际拿到过的启动期样本就是这类格式：

```text
[17:51:04 WRN] ⚠️ JWT 认证已禁用（仅开发环境），使用默认用户: admin
[17:51:04 INF] Building application...
[17:51:04 INF] Autofac 容器配置完成：已注册 UnitOfWorkFactory、TransactionInterceptor、所有 Repository 和所有 Service（支持多数据源）
[17:51:05 INF] Application built successfully
[17:51:05 INF] Starting MES API — Environment: Development
```

注意这里的模板只有 `{Message:lj}`，没有 `{Properties}`。所以单靠 `BeginScope()` 推进去的属性，不会自动在控制台上展开；必须像 `TraceId:{TraceId}|...` 这样直接写进 message template 里，最终控制台上才能看见。

### 3.2 Controller / Service / Repository trace 行

`AutoTraceFilter` 和 `TraceInterceptorBase` 会输出这种管道式文本：

```text
TraceId:{TraceId}|ENTRY|Controller.TraceTest.Login|Params:{Parameters}
TraceId:{TraceId}|EXIT|Controller.TraceTest.Login|Result:{Result}|Status:{Status}|Duration:{Duration}ms
TraceId:{TraceId}|ERROR|Controller.TraceTest.Login|Exception:{ExceptionType}|Duration:{Duration}ms
```

Service/Repository 同理，只是方法名会变成：

```text
Service.SomeService.SomeMethod
Repository.SomeRepository.SomeMethod
```

### 3.3 `SimpleTraceLogger` 的 `ME/RT/BT/ET`

`SimpleTraceLogger` 生成的是另一类更像 Java 旧系统的性能日志：

```text
TraceId:{TraceId}|ME:{MethodName}|RT:{RuntimeMs}|BT:{Y/N}|ET:{N/B/V/A/S}
```

字段含义：

- `ME`：方法名
- `RT`：耗时（毫秒）
- `BT`：是否超阈值（beyond threshold）
- `ET`：异常类型
  - `N`：无异常
  - `V`：参数/验证异常
  - `B`：业务异常
  - `A`：认证异常
  - `S`：系统异常

`TraceTestController` 里专门用 `TraceAsync()` / `SimpleTraceLogger` 模拟了：

- `TraceTest.Login`
- `TraceTest.LoginService`
- `TraceTest.UserRepository`
- `TraceTest.UpdateLoginTime`

所以一次 `/api/trace-test/login`，从代码意图上会出现一组 Controller + Service + Repository 的 trace 行。

### 3.4 SQL 日志

`SqlDiagnosticListener` 的文本风格仍然是相同思路：

```text
TraceId:{TraceId}|SQL_START|{Sql}|Params:{Params}
TraceId:{TraceId}|SQL_END|{Sql}|Duration:{Duration}ms
TraceId:{TraceId}|SQL_ERROR|{Sql}|Duration:{Duration}ms
```

也就是说，MES 的可见风格不是 JSON-first，而是：

- Serilog 负责外层时间/级别
- 业务自己负责把 trace / method / duration / sql 这些核心语义拼成稳定文本

---

## 4. 一个容易看错但很重要的点：它叫 TraceId，但很多时候取的不是 root trace id

`MES.Core.Utils.TraceManager.GetTraceId()` 现在返回的是：

```csharp
Activity.Current?.Id ?? GenerateTraceId()
```

不是：

```csharp
Activity.Current?.TraceId
```

`SimpleTraceLogger` 里也是：

- 先 `StartActivity(method)`
- 再把 `_activity?.Id` 记到日志文本里的 `TraceId:` 字段

这会带来两个含义：

1. 这个字段名虽然叫 `TraceId`，但语义更接近“当前 Activity 标识”。
2. 不同层级如果创建了新的子 Activity，日志上看到的 `TraceId:` 文本未必严格等于同一个 root trace id。

这点对 zigdesk 很重要，因为 zigdesk 现在的 `traceId / requestId / spanId` 语义其实更干净，**不应该为了模仿 MES 的外观，把自己的 trace 语义搞乱**。

---

## 5. 没有 SQL Server 时，哪些路径其实仍然能工作

这次分析里一个关键结论是：

- `MES.API` **启动时不会主动打开 SQL 连接**。
- `UnitOfWork` 里真正 `Open()` 连接，是第一次访问 `Connection` 属性时。
- `TraceTestController` 本身只注入 `ILogger<TraceTestController>`，内部逻辑也是 `Task.Delay + mock data`。

所以从代码上看：

- `/api/trace-test/login` **理论上可以脱库跑**；
- 真正把 DB 拽进来的，是：
  - 真实业务 Service / Repository 调用
  - 带 `[OpLog]` 的 action（因为会走 `OpLogFilter -> IOpLogService -> IUnitOfWork`）

这也解释了为什么“为了看清日志格式，就先把 SQL Server/SQLite 跑起来”并不是这次任务的最优先动作。**先理解代码里的日志语义，比先改数据库 provider 更重要。**

---

## 6. zigdesk 当前其实已经有什么

zigdesk 当前日志底座在 `packages/zigdesk-foundation/src/logging/`，它已经具备：

### 6.1 结构化记录模型

`LogRecord` 当前顶层字段已经有：

- `tsUnixMs`
- `level`
- `subsystem`
- `message`
- `traceId`
- `spanId`
- `requestId`
- `errorCode`
- `durationMs`
- `fields[]`

这比 `MES.backend` 的字符串拼装更强，因为它先有 canonical record，再决定怎么渲染。

### 6.2 多种输出方式

`ConsoleSink` 已经支持：

- `pretty`
- `compact`
- `json`

`JsonlFileSink` 已经支持 JSONL 文件落盘；`MultiSink` 已经支持多 sink fan-out。

### 6.3 trace 传播已经打通

zigdesk 当前不是“还没做 trace”，而是已经有：

- browser SDK 自动生成 `trace_id`
- runtime 保留 `request_id/trace_id`
- core invoke 链路建立 request-scoped trace context
- logger 通过 `TraceContextProvider` 自动注入 `traceId/requestId/spanId`
- event / channel envelope 也能带 `trace_id`

这在 `docs/framework/02-trace-propagation.md` 和 `packages/zigdesk-core/src/app/app.zig` 里都能对应上。

### 6.4 当前使用方式偏“结构化事件”

例如 `app.zig` 当前已经会写：

- `invoke received`
- `invoke dispatch started`
- `invoke dispatch completed`
- `invoke response emitted`

再把 `command/window/webview/origin` 放进 fields。

这说明 zigdesk 现在缺的不是“能不能记这些信息”，而是：

- 有没有统一的 boundary taxonomy
- 有没有统一的 operator-friendly renderer
- 有没有统一的耗时 helper

---

## 7. 两边真正的差异在哪里

### 7.1 MES.backend 的强项

- 文本长相稳定，人工扫日志很快
- `ENTRY / EXIT / ERROR / SQL_* / ME / RT / BT / ET` 这套词表比较固定
- 控制台和文件里都在讲“业务动作”而不是只讲原始属性

### 7.2 zigdesk 的强项

- 结构化 record 更强
- trace / request / span 语义更清晰
- JSONL、multi-sink、redaction 这些底层能力更成熟

### 7.3 zigdesk 当前缺口

- 缺一个官方的“运维视角日志 preset”
- 缺一个统一的 boundary/event taxonomy
- 缺一个低侵入的 duration helper，把“开始/结束/失败/耗时/阈值”统一下来
- 没有把 audit logging 单独定义成一个独立能力（如果未来要做的话）

---

## 8. 设计原则：zigdesk 应该怎么对齐，才不会把自己做弱

### 原则 1：结构化 `LogRecord` 继续做真源

不要把 zigdesk 的 canonical logging 退化成：

```text
字符串拼一行 -> 只输出字符串
```

应该反过来：

```text
先生成结构化记录 -> 再选择要不要渲染成 MES 风格文本
```

### 原则 2：对齐的是“可读体验”，不是“实现形态”

要学的是：

- 统一词表
- 统一边界
- 统一呈现

不要硬抄的是：

- 把所有字段都塞进字符串
- 混淆 traceId 和 activity id
- 把审计日志和应用日志混成一条流

### 原则 3：audit logging 单独设计

如果 zigdesk 未来也需要“谁做了什么操作”的落库审计，那应该像 `MES.backend` 的 `OpLog` 一样，作为**独立子系统**去设计，而不是往 console log 里继续堆字段。

### 原则 4：边界日志优先，逐层全埋点后置

不要一上来照抄 MES 的“所有 Service/Repository 都 trace 一遍”。

zigdesk 更适合先统一：

- invoke 入口
- authority 决策
- command 开始/结束/失败
- response 发回
- event/channel 关键出站点

---

## 9. 推荐的 zigdesk 调整方案

### 阶段 1：增加一个官方 operator console preset

目标：让 zigdesk 在不改 record schema 的前提下，先获得“像 MES 一样一眼能扫懂”的控制台体验。

建议：

- 保留当前 `pretty / compact / json`
- 新增一个面向运维的 preset（名字可以后定，例如 `ops` / `trace_compact` / `mes_compat`）

当前源码里的第一版实现，已经以 `foundation.ConsoleStyle.compatibility` 落地。

需要明确的是：这不是“所有日志一律强制转成 MES 文本”，而是**条件触发的兼容渲染**。

- 当记录里同时具备 `traceId` 和 `durationMs` 这类关键 operation 语义时，console sink 会输出 `TraceId|ME|RT|BT|ET`。
- 当这些语义不完整时，当前实现会安全回退到现有 compact 输出，而不是伪造一个看起来完整但语义不真的兼容行。

这个 preset 的职责不是发明新数据，而是把现有 record 渲染成稳定文本，例如：

```text
[info] core/invoke: invoke received trace=trc_xxx request=req_xxx command="notes.save"
[info] core/invoke: invoke dispatch completed trace=trc_xxx request=req_xxx duration_ms=42
[warn] authority/decision: authority decision trace=trc_xxx command="fs.readTextFile" decision="deny"
```

如果确实要给迁移期提供更像 MES 的长相，也可以额外提供一层兼容 renderer。

这里建议不要停留在“差不多像”，而是把兼容模式的目标明确成**直接输出这一类文本**：

```text
TraceId:trc_xxx|ME:core/invoke|RT:42|BT:N|ET:N
```

也就是说，兼容模式应优先满足下面这条约束：

> 当一条日志属于“operation 完成/失败”这一类边界事件时，console renderer 可以直接退化成 `TraceId|ME|RT|BT|ET` 五段式文本。

但它应该只是 **renderer**，不是新的底层 record model。

当前实现还额外做了一步很关键的收敛：

- logger 会把字段里的 `errorCode/error_code` 提升到 canonical `record.errorCode`
- logger 会把字段里的 `durationMs/duration_ms` 提升到 canonical `record.durationMs`

这样兼容 renderer 和 JSONL 都能复用同一份规范化后的记录，而不是各自再猜一次字段。

在第一版实现里，也应该把这件事理解为当前日志规范的一部分：

- 一旦被提升，`record.errorCode` 和 `record.durationMs` 就是 **canonical source of truth**；
- 原始字段仍然保留在 `fields[]` 中，主要用于兼容已有调用点和排查时保留上下文。

### 阶段 2：引入统一的 operation / duration helper

MES 的 `SimpleTraceLogger` 本质上解决的是一件事：

> 用最低侵入成本，稳定地产生 begin/end/error + duration + threshold 语义。

zigdesk 也需要这个能力，但应该以结构化形式表达。建议新增一个轻量 helper（名字后定），让调用方可以：

- 开始一个 operation
- 自动记录开始时间
- 在 success / error 时补齐 `durationMs`
- 根据阈值写 `beyond_threshold=true/false`
- 把异常映射成稳定的 `errorCode` 或 `errorKind`

最重要的是：

- 这些信息先进 `LogRecord`
- console preset 再决定是否渲染成 `ME/RT/BT/ET` 风格

如果走兼容模式，建议按下面的规则做字段映射：

| 兼容字段 | zigdesk 来源 | 说明 |
|---|---|---|
| `TraceId` | `record.traceId` | 保持 zigdesk 现有 trace 语义，不改成 Activity.Id 风格 |
| `ME` | `record.subsystem` 或 operation name | 首选稳定 subsystem；必要时允许 helper 显式覆盖 |
| `RT` | `record.durationMs` | 没有 duration 时不应该伪造 0，应该只在 operation 完结类日志上输出 |
| `BT` | `thresholdExceeded` 派生字段 | 有阈值且超阈值时 `Y`，否则 `N` |
| `ET` | error kind / error code 派生 | 无错误时 `N`；验证/权限/业务/系统错误可映射成固定兼容值 |

其中 `ET` 的兼容值建议先约束为：

- `N`：无错误
- `V`：验证类失败
- `A`：权限 / 授权 / 认证失败
- `B`：业务失败
- `S`：系统失败

这样兼容模式在视觉上就能更接近 `MES.backend`，但底层仍然保持 zigdesk 自己更清楚的 `errorCode` / `traceId` / `durationMs` 语义。

需要额外说明的是：当前实现里 `ET` 的来源有优先级。

1. 先看 canonical `record.errorCode`
2. 再看兼容字段 `errorCode/error_code`
3. 最后才在没有错误码时退回到按 log level 做 best-effort 分类

所以第三步的 fallback 只应该被理解为**展示层的兜底分类**，不应该被误读成真正的业务错误码。

### 阶段 3：统一 boundary event taxonomy

建议为高价值边界定义固定词表，而不是让 message 随手写：

- `entry`
- `exit`
- `error`
- `decision`
- `dispatch_started`
- `dispatch_completed`
- `response_emitted`
- `db_query_started`
- `db_query_completed`
- `db_query_failed`

这里不一定要新增顶层字段；初期完全可以先进 `fields[]`，例如：

- `event = "entry"`
- `event = "dispatch_completed"`
- `thresholdExceeded = true`

等词表稳定后，再决定是否上升为顶层 schema。

### 阶段 4：如果未来引入数据库，再单独补 db diagnostics

MES 的 SQL 可视化来自 `SqlDiagnosticListener`。zigdesk 现在没有等价层，不是缺陷，而是因为当前核心链路不是一个 SQL-first backend。

如果未来 zigdesk 某个宿主或插件引入 SQLite / Postgres / HTTP provider，需要的也不是“把 SQL 文本直接拼进日志里”，而是定义一个独立的 db instrumentation adapter：

- query start
- query finish
- query fail
- duration
- db system / statement summary / parameter policy

### 阶段 5：如果需要操作审计，再单开 audit channel

如果未来 zigdesk 也要支持：

- 谁在什么时候触发了哪个命令
- 来自哪个 window / origin
- 输入输出摘要是什么
- 是否成功

那么建议单独做一个 audit pipeline，而不是继续把这些东西硬塞到控制台文本里。

---

## 10. 建议不要做的事

### 不要做 1：为了“像 MES”，把 logger 改成字符串优先

这样会直接丢掉 zigdesk 现在最值钱的结构化能力。

### 不要做 2：把 `traceId` 的语义改成 MES 那种“字段名叫 TraceId，但实际装的是 Activity.Id”

zigdesk 现在 `traceId / requestId / spanId` 的语义是清楚的，应该保住。

### 不要做 3：为了这次分析去优先改 SQLite provider

当前任务的核心不是数据库适配，而是搞清楚日志设计本身。

### 不要做 4：把 audit 和 app log 混成一个东西

MES 当前就是分开的，zigdesk 更应该分开。

---

## 11. 一个更实际的对齐目标

如果把目标定义成：

> “zigdesk 的控制台输出，看起来也像 MES.backend 那样容易扫；但底层仍然保留更强的结构化能力。”

那么一个合理的完成态应该是：

### 控制台（operator-facing）

```text
[info] core/invoke: invoke received trace=trc_01 request=req_01 command="notes.save"
[info] authority/decision: authority decision trace=trc_01 request=req_01 decision="allow"
[info] core/invoke: invoke dispatch completed trace=trc_01 request=req_01 duration_ms=42
```

或者在兼容模式下，直接输出：

```text
TraceId:trc_01|ME:core/invoke|RT:42|BT:N|ET:N
```

如果是失败场景，则目标长相应当收敛到这一类文本：

```text
TraceId:trc_01|ME:core/invoke|RT:42|BT:N|ET:S
TraceId:trc_01|ME:authority/decision|RT:3|BT:N|ET:A
```

这里的关键不是把所有日志都强行压成 `ME/RT/BT/ET`，而是：

- **兼容模式下的关键边界日志**要能稳定产出这类文本；
- 同时 JSONL 仍然保留完整结构化字段，避免可观测性退化；
- 在当前第一版里，这种兼容输出是 opportunistic 的，不保证覆盖每一条普通日志。

对于 `core/invoke` 当前已落地的第一版，还要再明确一层：

- `durationMs` 表示**从 invoke 起点开始累计到当前日志时刻的耗时**；
- 所以 `invoke dispatch completed` 和 `invoke response emitted` 的 `RT` 可能不同；
- 这不是冲突，而是因为它们描述的是 invoke 生命周期中的不同边界点。

### JSONL（machine-facing canonical stream）

```json
{
  "tsUnixMs": 1741687365123,
  "level": "info",
  "subsystem": "core/invoke",
  "message": "invoke dispatch completed",
  "traceId": "trc_01",
  "requestId": "req_01",
  "spanId": "command",
  "durationMs": 42,
  "fields": [
    { "key": "command", "value": "notes.save" },
    { "key": "event", "value": "dispatch_completed" }
  ]
}
```

这会让 zigdesk 同时拥有：

- MES 那种可扫性
- 比 MES 更好的结构化搜索/下游处理能力

---

## 12. 推荐验证方式

后续如果真的开始实现，不建议一上来跑“大集成验证”，而建议按这个顺序验：

1. **foundation 层 renderer 单测**
   - 给定 `LogRecord`
   - 验证 `ops/mes_compat` console preset 输出是否稳定

2. **logger helper 单测**
   - 验证 duration / threshold / error 映射是否正确

3. **core invoke 路径集成测试**
   - 复用现有 trace context
   - 验证 request/response/command/authority 日志字段

4. **JSONL + console 双输出 smoke test**
   - 确保 console 是人类友好文本
   - JSONL 仍然保持 canonical structured record

---

## 13. 最终结论

这次对齐工作不应该被表述成：

> “给 zigdesk 加一个像 MES.backend 那样的日志系统。”

更准确的表述是：

> “在 zigdesk 现有结构化日志底座之上，补一层像 MES.backend 那样稳定、易扫、面向运维的呈现和词表。”

这条路的好处是：

- 能得到 MES 的可读性
- 不会丢掉 zigdesk 现在更好的结构化能力
- 后续要扩到 JSONL、审计、db instrumentation，也不会被字符串格式反噬
