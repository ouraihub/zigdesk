# A2 + A3 执行打勾清单

## 使用方式

本清单用于执行 `A2 + A3` 首步落地任务时逐项勾选。

建议配合以下文档一起使用：

- `04-llm-implementation-tasks.md`
- `05-a2-a3-first-step-checklist.md`

执行原则：

- 一次只推进一个小项
- 每完成一个动作就回写勾选状态
- 不把 B1 及后续任务混入本清单

---

## 1. 目录与骨架

- [x] 新建 `apps/notegen-desktop/`
- [x] 新建 `apps/notegen-desktop/zigdesk.json`
- [x] 新建 `apps/notegen-desktop/src-zig/`
- [x] 新建 `apps/notegen-desktop/src/`
- [x] 新建 `apps/notegen-desktop/dist/`
- [x] 新建 `apps/notegen-desktop/capabilities/`
- [x] 新建 `apps/notegen-desktop/permissions/`
- [x] 新建前端基础文件（如 `index.html`、`package.json`、`tsconfig.json`）

完成判定：

- [x] 产品原型目录已独立存在，不再依赖 `examples/hello` 充当产品目录

---

## 2. Manifest 与窗口配置

- [x] `zigdesk.json` 已设置 `productName`
- [x] `zigdesk.json` 已设置 `identifier`
- [x] `zigdesk.json` 已设置 `version`
- [x] `zigdesk.json` 已配置 `build.frontendDist`
- [x] `zigdesk.json` 已配置 `build.devUrl`
- [x] `zigdesk.json` 已配置 `beforeDevCommand`
- [x] `zigdesk.json` 已配置 `beforeBuildCommand`
- [x] `zigdesk.json` 已声明单窗口 `main`
- [x] `zigdesk.json` 已声明最小安全能力集

完成判定：

- [x] manifest 能表达一个最小单窗口产品原型

---

## 3. 能力与权限最小集

- [x] `capabilities/main-desktop.json` 已创建或补齐
- [x] `permissions/app.default.json` 已允许 `app.getMetadata`
- [ ] 若前端需要当前窗口信息，已补齐 `window.getCurrent` 对应权限
- [x] 未提前开放 `fs.*`
- [x] 未提前开放 `store.*`
- [x] 未提前开放 `sql.*`
- [x] 未提前开放 `http.*`

完成判定：

- [x] 权限范围只覆盖本步最小演示功能

---

## 4. 前端最小产品壳

- [x] 前端入口已建立
- [x] 页面能显示应用标题
- [x] 页面能显示运行状态区域
- [x] 页面已提供 `Invoke Metadata` 按钮
- [x] 页面已提供输出区域
- [x] 前端已接入 `@zigdesk/api` 或当前仓库中的等价调用方式
- [x] 点击按钮后会发起 `app.getMetadata` 调用
- [ ] 调用成功后会把结果显示到页面上

完成判定：

- [x] 前端不再只是静态占位，而是具备最小宿主交互

---

## 5. `src-zig/main.zig` 最小宿主入口

- [x] `src-zig/main.zig` 不再是 placeholder
- [x] 宿主入口能创建主窗口
- [x] 宿主入口能加载前端内容
- [x] 宿主入口能承接最小 bridge
- [x] `app.getMetadata` 调用链已打通
- [x] 未把 `workspace/notes/settings/search` 业务逻辑提前塞进本文件
- [x] 未把 smoke harness 的测试专用逻辑整块复制进产品实现

完成判定：

- [x] 产品原型拥有最小但真实的宿主启动链路

---

## 6. 最小验证路径

- [x] 已记录当前采用的运行/验证方式
- [x] 已明确该方式为何适用于当前仓库现实
- [ ] 已验证页面可以显示
- [ ] 已验证 `app.getMetadata` 返回成功
- [x] 已记录验证时依赖的命令或步骤
- [x] 未把本步扩成完整 CLI dev 平台重构

完成判定：

- [x] 本步存在清晰、可重复的最小验证方式

---

## 7. 边界检查

- [x] 本步未开始 B1 模块拆分
- [x] 本步未实现 `workspace.selectRoot`
- [x] 本步未实现 `settings.get / settings.set`
- [x] 本步未实现 `notes.list / notes.read / notes.save`
- [x] 本步未引入 SQL / HTTP / AI / RAG
- [x] 本步未继续把产品功能堆在 `examples/hello`

完成判定：

- [x] 本步范围仍严格停留在 A2 + A3

---

## 8. 总体验收

只有以下项目全部满足，才算本步完成：

- [x] `apps/notegen-desktop` 存在
- [x] 有独立 `zigdesk.json`
- [x] 有独立 `src-zig/` 与前端目录
- [ ] 页面可以显示最小应用壳
- [ ] `app.getMetadata` 调用成功
- [x] 有清晰记录下来的最小验证方式

---

## 9. 完成后进入下一步

当本清单全部勾完后，下一任务才进入：

- [ ] B1：建立产品宿主模块结构

建议模块：

- `workspace/`
- `notes/`
- `settings/`
- `search/`
- `commands/`
