# notegen-desktop

这是基于 `zigdesk` 的独立产品原型目录。

当前目标不是完整 note-gen，而是先验证并推进一个可演示的单窗口本地笔记原型：

- 独立产品目录结构
- 独立宿主入口
- bundled 模式窗口启动
- 工作区 / 笔记 / 搜索 / 设置命令闭环
- 单窗口工作台 UI

## 当前目录

- `zigdesk.json`：产品原型 manifest
- `capabilities/`：能力声明
- `permissions/`：权限声明
- `src-zig/`：宿主入口
- `src/`：当前前端源码（workspace / notes / editor / search / settings）
- `dist/`：当前 bundled 静态产物（由 Vite 单文件构建产出）

## 运行 bundled 原型

建议先在 `apps/notegen-desktop/` 下安装前端依赖：

```text
pnpm install
pnpm build
```

然后在仓库根目录执行：

```text
zig build run-notegen-desktop-prototype
```

运行后会打开单窗口原型，当前可直接看到并操作：

- workspace 连接 / 最近工作区
- 笔记列表与打开
- 目录分组的笔记列表与刷新摘要
- 新建 / 重命名 / 删除
- 编辑保存反馈
- 未保存草稿切换保护
- 基础搜索与 rebuild
- 设置页主题保存与 recent 管理

## 当前开发模式

### 前端开发服务器

在 `apps/notegen-desktop/` 下运行：

```text
pnpm dev
```

当前 `zigdesk.json` 已配置：

- `devUrl: http://localhost:5173`
- `beforeDevCommand: pnpm dev`

### `zigdesk dev` 当前状态

当前 `zigdesk dev apps/notegen-desktop` 已能：

- 生成 `.zigdesk/generated`
- 生成 `src/generated`
- 写出 `target/zigdesk/dev/session.json`
- 写出前端 helper 脚本：
  - `target/zigdesk/dev/start-frontend.cmd`
  - `target/zigdesk/dev/start-frontend.sh`
- 写出宿主 helper 脚本：
  - `target/zigdesk/dev/start-host.cmd`
  - `target/zigdesk/dev/start-host.sh`
- 写出 `target/zigdesk/dev/README.txt`

当前 host helper 会调用仓库里的 notegen 运行入口：

```text
zig build run-notegen-desktop-prototype
```

因此宿主启动虽然仍是单独一步，但已经不需要手动猜测或记忆运行命令。

对于本仓库里的 notegen 原型，当前最稳的方式仍是：

```text
zig build run-notegen-desktop-prototype
```

如果走 dev 模式，当前推荐顺序是：

1. 在 `apps/notegen-desktop/` 下运行 `pnpm dev`
2. 在仓库根目录运行 `zig-out/bin/zigdesk dev apps/notegen-desktop`
3. 运行生成出来的 `target/zigdesk/dev/start-host.cmd`（或 `.sh`）

### 启动日志

当前 notegen 宿主启动阶段已接入 foundation logger：

- 控制台可看到 `notegen/startup` 日志
- 文件会落到：`apps/notegen-desktop/target/logs/startup.jsonl`

## 说明

当前原型已经同时具备：

- 独立产品目录
- 独立宿主入口
- 源码侧单窗口工作台
- bundled 侧可直接运行的单文件静态产物
- 宿主运行时从项目自己的 `zigdesk.json`、`capabilities/`、`permissions/` 读取配置

当前 `dist/` 仍是 checked-in 产物，但不再是单纯 placeholder，而是为 bundled 运行稳定性保留的实际构建结果。

当前对 `zigdesk bundle apps/notegen-desktop` 的理解也要更新：

- 在先执行过仓库根目录 `zig build` 的前提下，bundler 会把 `zig-out/bin/notegen-desktop-prototype.exe` 复制进 `target/zigdesk/bundle/app/bin/`
- 也就是说，notegen 的 dir bundle 已不再只有 `app-host-placeholder.txt`
- 但 `updater.json` 仍然是 placeholder，当前 bundle 仍不应被视为完整分发安装包
