# A2 + A3 首步落地实施清单

## 1. 文档目的

本清单把前序规范中的“第一步”落成可执行文档，避免执行要点只停留在聊天记录里。

这里采用的判断是：

- 按 `04-llm-implementation-tasks.md` 的任务编号，最早任务是 **A2. 建立独立产品原型目录**
- 但按当前 `zigdesk` 仓库现实，真正应一次性落掉的是 **A2 + A3**：
  - 建立独立产品原型目录
  - 跑通该原型的最小启动链路

原因是当前仓库里：

- `packages/zigdesk-cli/src/init.zig` 已经具备大部分 A2 脚手架生成能力
- 但 `packages/zigdesk-cli/src/dev.zig` 仍明确写着 `host-run pending`
- 新项目生成后的 `src-zig/main.zig` 仍只是 placeholder
- `build.zig` 当前的真实验证路径仍主要围绕 `examples/hello` 与 `examples/windows-native-smoke`

因此，如果只做空目录式的 A2，价值有限；更合理的做法是把 A2 当作 A3 的载体，一次做出“独立产品原型 + 最小可运行链路”。

---

## 2. 本步目标

交付一个独立于 `examples/hello` 的产品原型目录，建议位置：

```text
apps/notegen-desktop
```

并满足以下最小结果：

- 有独立 `zigdesk.json`
- 有独立 `src-zig/` 与前端目录
- 能显示最小应用壳页面
- 能调用 `app.getMetadata`
- 验证路径不再依赖“继续往 `examples/hello` 堆产品功能”

---

## 3. 现状判断依据

### 已有条件

- `examples/hello` 已证明最小前后桥接链路可跑
- `examples/hello/src/main.ts` 已演示：
  - `app.getMetadata`
  - `window.getCurrent`
  - `event.emit`
  - channel demo
- `packages/zigdesk-cli/src/init.zig` 已能生成：
  - `zigdesk.json`
  - `src-zig/`
  - `src/`
  - `dist/`
  - `capabilities/`
  - `permissions/`
- 文档已明确推荐前端技术栈优先考虑 `Svelte + TypeScript`

### 当前缺口

- 仓库中还没有真正的 `apps/` 或 `products/` 下产品原型
- 生成后的宿主入口仍是 `zigdesk host placeholder`
- CLI 的 `dev` 仍停在“host-run pending”
- 当前产品级验证仍主要借助 example 路径

---

## 4. 实施范围

### 4.1 本步必须做

1. 新建独立产品目录
2. 生成或补齐产品原型骨架
3. 为该原型补最小宿主启动链路
4. 为该原型补最小前端壳层
5. 打通 `app.getMetadata` 命令调用回路
6. 给出清晰的最小验证方式

### 4.2 本步明确不做

- `workspace/notes/settings/search` 正式业务模块拆分
- 文件系统笔记读写闭环
- SQL / HTTP / AI / RAG
- 同步、多窗口、更新器
- 面向所有产品目录的完整通用 dev 平台重构

---

## 5. 建议目录结果

建议至少形成如下结构：

```text
apps/
  notegen-desktop/
    zigdesk.json
    index.html
    package.json
    tsconfig.json
    capabilities/
      main-desktop.json
    permissions/
      app.default.json
      window.default.json   # 若本步需要
    src/
      main.ts
      App.svelte            # 若采用 svelte-ts
    src-zig/
      main.zig
    dist/
      index.html            # 最小占位或构建产物
```

---

## 6. 文件级实施清单

## 6.1 建立产品目录

目标：

- 不再把产品原型继续塞进 `examples/hello`

建议动作：

- 新建 `apps/notegen-desktop`
- 优先复用 `zigdesk init` 的生成结构，而不是手写一套完全不同的骨架

验收：

- 目录存在
- 基础文件完整

---

## 6.2 编写 `apps/notegen-desktop/zigdesk.json`

目标：

- 让原型有独立 manifest

要求：

- `productName` 指向 notegen 原型
- 配置单窗口 `main`
- `frontendDist` 指向本产品目录下的 `dist`
- `devUrl` 与前端开发服务器匹配
- `beforeDevCommand` / `beforeBuildCommand` 仅保留最小需要的前端命令

建议：

- 初期尽量贴近 `examples/hello/zigdesk.json`
- 不要在这一步提前塞入复杂 bundle 或未来能力配置

验收：

- manifest 可被现有链路正确解析

---

## 6.3 编写能力与权限声明

目标：

- 保持最小安全边界，不提前放大权限面

本步建议只开放：

- `app.getMetadata`
- 如确有需要，再加 `window.getCurrent`

不建议本步开放：

- `fs.*`
- `store.*`
- `sql.*`
- `http.*`

验收：

- 权限声明与最小演示功能一致

---

## 6.4 编写前端最小壳层

目标：

- 先证明产品原型不是空目录，而是真能显示与交互

前端建议内容：

- 页面标题
- 运行状态文案
- 一个 `Invoke Metadata` 按钮
- 一个输出区域

建议参考：

- `examples/hello/src/main.ts`

但要注意：

- 不要把 smoke demo 的全部交互都复制进来
- 本步重点是“最小产品壳”，不是“功能演示大全”

验收：

- 页面可显示
- 点击按钮可看到 metadata 输出

---

## 6.5 编写 `src-zig/main.zig` 最小宿主入口

目标：

- 让产品原型拥有真实宿主入口，而不是 placeholder

建议来源：

- 参考 `examples/hello/src-zig/main.zig` 中已证明可跑的最小链路

要求：

- 至少能创建主窗口
- 至少能承接前端最小桥接
- 至少能让 `app.getMetadata` 跑通

注意：

- 不要在这一步引入 `workspace/notes/settings/search` 业务模块
- 不要把 smoke harness 的测试逻辑整块搬进产品原型
- 本步需要的是“最小真实产品宿主”，不是“测试专用 harness”

验收：

- 不再输出 `zigdesk host placeholder`
- 宿主链路能支撑页面启动与 metadata 调用

---

## 6.6 确定最小验证路径

目标：

- 给本步留下稳定、可重复的验证方法

现实约束：

- 当前 `packages/zigdesk-cli/src/dev.zig` 仍写着：
  - `[host-run] pending -> external launcher wiring is not implemented yet`

因此本步建议：

- 优先复用当前 example 已验证的最小方式
- 验证重点放在“产品原型链路已真实存在”
- 不把本步扩大成完整 CLI dev 平台重构

验收：

- 至少有一条明确记录下来的最小运行/验证方式

---

## 7. 完成验收

完成本步后，应同时满足：

1. `apps/notegen-desktop` 存在
2. 有独立 `zigdesk.json`
3. 有独立 `src-zig/` 与前端目录
4. 页面可以显示最小壳层
5. `app.getMetadata` 调用成功
6. 有清晰的最小验证方式

---

## 8. 风险与约束

### 风险 1：把 A2 做成“只多了一个空目录”

规避：

- 验收直接对齐 A3，不接受纯目录迁移式完成

### 风险 2：过早进入 B1 模块拆分

规避：

- 在最小宿主链路跑通前，不做 `workspace/notes/settings/search/commands` 正式拆分

### 风险 3：顺手扩成完整 dev 链路重构

规避：

- 本步只解决一个产品原型的最小验证路径，不追求通用平台化

### 风险 4：把 `examples/hello` 的 smoke 逻辑原样复制为产品实现

规避：

- 只复用最小桥接和启动链路
- 测试 harness 与产品代码保持边界

---

## 9. 本步完成后的下一任务

本步完成后，再进入：

### B1. 建立产品宿主模块结构

建议模块：

- `workspace/`
- `notes/`
- `settings/`
- `search/`
- `commands/`

进入 B1 的前提是：

- 独立产品原型已存在
- 最小宿主启动链路已跑通

否则模块拆分只会落在错误边界上。
