# NoteGen on Zigdesk Implementation Progress Log

> 用途：把当前实现进度、已完成任务、当前进行中的任务、已知注意点落到仓库里，避免聊天上下文因编辑器崩溃而丢失。

## 当前状态

- 当前已推进到：**C5 准备实现阶段**
- 当前正在做：**`notes.rename` / `notes.delete` 的探索与方案收敛**
- 当前尚未开始前端阶段 D

---

## 已完成任务

### A2 + A3

- 已建立独立产品原型目录：`apps/notegen-desktop/`
- 已打通最小宿主启动链路
- 已补最小前端壳与 `app.getMetadata` 调用
- 宿主配置已改为读取产品自己的：
  - `zigdesk.json`
  - `capabilities/`
  - `permissions/`

### B1

- 已建立 `src-zig/` 产品模块骨架：
  - `commands/`
  - `workspace/`
  - `notes/`
  - `settings/`
  - `search/`
- `main.zig` 已收窄为入口组装
- 已建立 `host.zig` / `root.zig`

### B2

- 已实现：
  - `workspace.selectRoot`
  - `workspace.getCurrent`
- 已加入会话内 workspace 状态
- 已补宿主级 invoke-flow 测试

### B3

- 已实现：
  - `settings.get`
  - `settings.set`
- 已落最小持久化（JSON 文件）
- 已补“重启后仍可读取”的测试

### B4

- 已实现 workspace guard
- 已限制：
  - 仅当前 workspace
  - 仅 `.md`
  - 拒绝越界路径
- `workspace.selectRoot` 的绝对路径 canonicalize 问题已修复

### C1

- 已实现：`notes.list`
- 返回契约已收敛为：**原始 `NoteSummary[]`**，不是对象包裹
- 只暴露已实现命令，不提前暴露未来命令

### C2

- 已实现：`notes.read`
- 已返回 `NoteDocument`
- 已补专用错误码：`VALIDATION_NOTE_NOT_FOUND`
- 已修复：
  - 多行 JSON 转义
  - 缺失父目录时的 not-found 语义

### C3

- 已实现：`notes.create`
- 已支持：
  - `title`
  - `path`
- 已补专用错误码：`VALIDATION_NOTE_ALREADY_EXISTS`
- 创建后已能被 `notes.list` 看到

### C4

- 已实现：`notes.save`
- 当前语义：
  - 覆盖正文
  - 保留当前 frontmatter 约定
  - 返回 `updatedAt`
- 已通过 task-card 语义验收

---

## 当前进行中：C5

### 任务目标

实现：

- `notes.rename`
- `notes.delete`

满足任务卡要求：

- 重命名与删除行为正确
- 列表与当前编辑态同步更新

> 当前阶段先做**后端文件生命周期行为**，不提前扩完整前端同步系统。

### 当前已知输入

- `notes/root.zig` 已有：
  - `notes.list`
  - `notes.read`
  - `notes.create`
  - `notes.save`
- `workspace guard` 已可复用
- `packages/zigdesk-plugins/src/common.zig` 已有：
  - `deletePath`
  - `fileExists`
- 当前 `notes.default.json` 已开放到：
  - `notes.list`
  - `notes.read`
  - `notes.create`
  - `notes.save`

### C5 当前待落内容

- `notes.rename` handler
- `notes.delete` handler
- host invoke-flow 测试
- `notes.default.json` 权限补齐

---

## 已确认的实现约定

### 已采用

- 前端只调产品域命令，不直接调底层 `fs.*`
- 产品原型目录自带 manifest / capability / permission
- 当前原型优先保证“最小闭环可运行”
- 笔记文件只处理 Markdown

### 已知非阻塞注意点

- `notes.create` 目前允许 workspace 内绝对路径，边界安全成立，但命令面稍宽
- `notes.save` 当前返回是：
  - `{"updatedAt": ...}`
  而不是设计示例里的：
  - `{ saved: true, updatedAt }`
- `notes.save` 当前是“按现有约定保留 frontmatter”，不是逐字节原样保留

---

## 当前建议恢复点

如果会话中断，下一步应从这里继续：

1. 读取本文件
2. 继续 `C5`：实现 `notes.rename` / `notes.delete`
3. 跑：
   - `zig build test-notegen-desktop-prototype`
   - `zig build run-notegen-desktop-prototype`
4. 做 Oracle 复核
5. 若通过，再进入阶段 D

---

## 最近稳定结论

- A2+A3：通过
- B1：通过
- B2：通过
- B3：通过
- B4：通过
- C1：通过
- C2：通过
- C3：通过
- C4：通过
- C5：**进行中**
