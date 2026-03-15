# NoteGen on Zigdesk Implementation Progress Log

> 用途：把当前实现进度、已完成任务、当前进行中的任务、已知注意点落到仓库里，避免聊天上下文因编辑器崩溃而丢失。

## 当前状态

- 当前已推进到：**D6 + Search UI 完成，notegen 启动日志已接入 foundation logger，P2 已补未保存草稿保护与目录分组列表首刀**
- 当前正在做：**无进行中的 notegen 原型任务；当前状态可直接继续产品化增强**
- 当前尚未开始：**更细交互 polish / 更完整 bundler 产品化**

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
  - 返回前端安全的毫秒级 `updatedAt`
- 已通过 task-card 语义验收

### C5

- 已实现：
  - `notes.rename`
  - `notes.delete`
- 已补：
  - `notes.default.json` 权限开放
  - `host.zig` invoke-flow 测试
- 已验证：
  - 重命名后列表反映新路径
  - 删除后列表不再返回该笔记

### E1

- 已实现：`search.query`
- 当前语义：
  - 基于当前 workspace 扫描 Markdown 文件
  - 支持按路径 / 标题 / 简单内容匹配
  - 返回搜索命中列表（含 path/title/excerpt）

### E2

- 已实现：`search.rebuild`
- 当前语义：
  - 对当前 workspace 做一次全量 Markdown 扫描计数
  - 当前为无持久索引的 `workspace-scan` 语义
  - 返回 `{ rebuilt: true, count, strategy }`
- 已补：
  - `search.default.json` 权限
  - `main-desktop` capability 权限映射
  - `host.zig` search invoke-flow 测试

### E3

- 已补基础事件同步：
  - `workspace.changed`
  - `settings.changed`
  - `notes.index.updated`
- 当前语义：
  - `workspace.selectRoot` 成功后发 `workspace.changed`
  - `settings.set` 成功后发 `settings.changed`
  - `notes.create/save/rename/delete` 成功后发 `notes.index.updated`
- 已补：
  - `workspace.listRecent`
  - 对应宿主 invoke / event 测试

### D2

- 已实现：工作区路径输入、连接、当前工作区展示、recent 回显
- 前端当前使用：
  - `workspace.getCurrent`
  - `workspace.selectRoot`
  - `workspace.listRecent`
  - `settings.get`
  - `settings.set`

### D3

- 已实现：笔记列表加载、刷新、点击打开
- 前端当前使用：
  - `notes.list`
  - `notes.read`

### D4

- 已实现：编辑区正文修改、脏状态提示、保存反馈
- 前端当前使用：
  - `notes.save`
- 保存后会：
  - 刷新笔记列表
  - 保持当前选中项
  - 显示更新时间反馈

### D5

- 已实现：
  - 新建笔记
  - 重命名笔记
  - 删除笔记
- 当前前端直接调用：
  - `notes.create`
  - `notes.rename`
  - `notes.delete`
- CRUD 完成后会同步刷新列表与当前编辑态

### D6

- 已实现：设置页与主题保存/回显
- 当前前端直接调用：
  - `settings.get`
  - `settings.set`
- 当前已支持：
  - `light`
  - `dark`
  - `system`
  - recent workspaces 清理与回显

### Search UI

- 已实现：
  - 搜索输入
  - `search.query`
  - `search.rebuild`
  - 搜索结果点击打开笔记
- 当前搜索语义与后端保持一致：
  - path / title / 简单正文匹配

### 前端构建链

- `apps/notegen-desktop/package.json` 已补 `vite` 开发依赖
- `apps/notegen-desktop` 当前通过 `vite-plugin-singlefile` 产出单文件 bundled 页面
- 原因：避免 `file:///` bundled 运行下的外链 module 脚本白屏问题
- `pnpm build` 已可直接产出可运行的 `dist/`
- 当前 bundled 产物已更新为 Vite 单文件构建结果

### 启动日志

- 当前 notegen 宿主启动链已接入 foundation logger
- 控制台可看到：`notegen/startup` 结构化启动日志
- 文件会落到：
  - `apps/notegen-desktop/target/logs/startup.jsonl`
- 这同时证明：
  - `packages/zigdesk-foundation/logging` 已不再只是未接线能力
  - notegen 启动主链已有真实使用点

### F2 dev host helper

- `zigdesk dev` 已不再只停在 `session.json` 与前端 helper：
  - 对于已知 repo 内运行入口的项目，会额外生成：
    - `target/zigdesk/dev/start-host.cmd`
    - `target/zigdesk/dev/start-host.sh`
- 当前已接上的 repo-integrated host run：
  - `apps/notegen-desktop` -> `zig build run-notegen-desktop-prototype`
- 当前边界：
  - frontend dev server 仍需开发者自己启动
  - 但 host-run 已不再是 README 里纯手工猜命令的状态

### F3 bundler host artifact

- `zigdesk bundle` 已不再对 notegen 一律写 `app-host-placeholder.txt`
- 当前已接上的 host artifact 来源：
  - manifest `build.hostBinary`（相对 `project_dir` 解析）
  - 兼容 fallback：`apps/notegen-desktop` -> `zig-out/bin/notegen-desktop-prototype.exe`
- 当前语义：
  - 若 manifest 显式声明 `build.hostBinary`，则优先使用它
  - 若该字段未声明，则保留 notegen 的旧 fallback
  - 若最终选中的宿主产物不存在，仍回退 placeholder
- 当前仍未完成：
  - updater metadata 仍只是 manifest 可声明，不是真实更新系统
  - host artifact 仍只是“静态路径声明 + 兼容 fallback”，还没有更完整的项目产物交接约定

### F3 updater metadata

- `zigdesk bundle` 已不再把 updater metadata 完全硬编码死在 bundler 内部
- 当前已接上的 updater metadata 来源：
  - manifest `bundle.updater.url`
  - manifest `bundle.updater.signature`
  - manifest `bundle.updater.checksum`
- 当前语义：
  - 若 manifest 显式声明对应字段，则优先使用它
  - 若字段缺失，则仅该字段回退到 placeholder
  - `version/platform/arch/notes` 仍维持现有 bundler 生成语义
- 当前仍未完成：
  - 这还不是 release pipeline，也没有真实签名/校验生成流程
  - updater metadata 仍未与真实发布产物绑定

### P2 unsaved-draft protection

- 前端已不再只显示“有未保存修改”文案，而是会在真正可能丢稿的路径上拦截
- 当前已补保护的入口：
  - reload state
  - workspace 切换
  - notes refresh
  - 从列表打开其他笔记
  - 从 search 结果打开笔记
  - 创建并切换到新笔记
  - 重命名后重新打开当前笔记
  - 浏览器 / WebView reload 或关闭前的 `beforeunload`
- 当前语义：
  - 若当前笔记有未保存修改，继续上述操作前会先弹原生确认
  - 若用户取消，则保留当前草稿
  - 删除笔记确认也会在有脏草稿时明确提示未保存内容会一起丢失

### P2 grouped note tree + refresh summary

- 笔记列表已不再只是单纯平铺卡片，而是按父目录分组显示
- 当前已补：
  - root 级笔记分组（`Workspace root`）
  - 嵌套目录分组（例如 `notes/`、`archive/2026/`）
  - 最小刷新摘要：笔记数、目录数、最后刷新时间
- 当前语义：
  - 仍然复用现有 `notes.list` 返回的 `NoteSummary[]`
  - 不引入新的后端 API
  - 保持现有 `selectedNotePath` 选中语义与打开逻辑
- 当前边界：
  - 这还不是可折叠/可拖拽的完整文件树
  - 当前只是把列表推进到更接近文件树浏览的分组层级

---

## 当前建议下一步：P2 继续打磨文件树/刷新体验 / F3 更完整 bundler 产品化

### 推荐目标

优先继续：

 - 文件树继续细化（折叠、排序、更多层级交互如有必要）
 - 刷新策略继续细化（显式 stale/同步提示等）
 - updater metadata 从 manifest 声明推进到真实 release metadata 来源
 - `build.hostBinary` 之上更完整的 host artifact 交接约定（多平台/sidecar/输出约束）

原因：

- 后端命令面已具备 `workspace + notes + settings + search`
- D2-D4 已形成最小可用闭环，继续做应优先补“用户还能实际点击什么”
- `zigdesk dev` 已能为 notegen 原型生成 host helper，host-run 缺口已从“纯 pending”推进到“可直接执行的 repo helper”
- bundler 已能优先读取 manifest `build.hostBinary`，updater 也已支持 manifest `bundle.updater`；剩下的是真实 release metadata 与更完整的 artifact 约定
- 当前最容易误伤用户内容的“未保存草稿直接丢失”路径已经补上，目录分组列表和刷新摘要也已补首刀，下一步更适合继续做文件树细节或回到 bundler 通用化

> 当前环境下，下一步更适合继续补产品交互面，而不是再回头横向扩一层新的后端能力。

### 当前已知输入

- `notes/root.zig` 已有：
  - `notes.list`
  - `notes.read`
  - `notes.create`
  - `notes.save`
  - `notes.rename`
  - `notes.delete`
- `search/root.zig` 已有：
  - `search.query`
  - `search.rebuild`
- `workspace guard` 已可复用
- 当前能力/权限已补齐到：
  - `workspace.default`
  - `settings.default`
  - `notes.default`
  - `search.default`

---

## 已确认的实现约定

### 已采用

- 前端只调产品域命令，不直接调底层 `fs.*`
- 产品原型目录自带 manifest / capability / permission
- 当前原型优先保证“最小闭环可运行”
- 笔记文件只处理 Markdown
- 当前 search 采用“按需扫描 + 显式 rebuild 返回计数”，不提前引入持久索引

### 已知非阻塞注意点

- `notes.create` 目前允许 workspace 内绝对路径，边界安全成立，但命令面稍宽
- `notes.save` 当前返回是：
  - `{"updatedAt": <milliseconds>}`
  而不是设计示例里的：
  - `{ saved: true, updatedAt }`
- `notes.save` 当前是“按现有约定保留 frontmatter”，不是逐字节原样保留

---

## 当前建议恢复点

如果会话中断，下一步应从这里继续：

1. 读取本文件
2. 从现有 `apps/notegen-desktop/src/main.ts` 继续做 P2 交互增强，或从 `packages/zigdesk-cli/src/dev.zig` 继续做 host-run 自动化
3. 跑：
   - `pnpm build`
   - `zig build test-notegen-desktop-prototype`
   - 如需检查启动日志，再跑 `zig build run-notegen-desktop-prototype`
4. 做 Oracle 复核
5. 若通过，再考虑更细的 UI 扩展或原型打磨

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
- C5：通过
- E1：通过
- E2：通过
- E3：通过
- D2：通过
- D3：通过
- D4：通过
- D5：通过
- D6：通过
- Search UI：通过
