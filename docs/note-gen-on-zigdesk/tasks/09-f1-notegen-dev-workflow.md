# F1 notegen-dev 工作流说明

## 目标

让新开发者按文档即可把 `apps/notegen-desktop` 跑起来，并理解当前 bundled 验证路径和 dev 模式的边界。

## 前提

- 在仓库根目录工作：`E:/workspace/opencode-dev/zigdesk`
- 已安装：
  - `zig`
  - `node`
  - `pnpm`

## 一次性安装

在 `apps/notegen-desktop/` 下执行：

```text
pnpm install
```

## 方式 A：bundled 原型验证（当前最稳）

### 1. 构建前端产物

```text
pnpm build
```

说明：

- 当前 notegen 使用 `vite-plugin-singlefile`
- 目的是避免 bundled `file:///` 模式下的外链 module 脚本白屏问题

### 2. 启动原型窗口

回到仓库根目录执行：

```text
zig build run-notegen-desktop-prototype
```

### 3. 当前可验证项

- workspace 选择 / recent 回显
- 笔记列表加载与打开
- 新建 / 重命名 / 删除
- 编辑 / 保存反馈
- 基础搜索 / rebuild
- 设置页主题保存与回显
- `Invoke Metadata`
- `Test Authority Deny`

## 方式 B：当前 dev 工作流

### 1. 启动前端 dev server

在 `apps/notegen-desktop/` 下执行：

```text
pnpm dev
```

当前配置来源：`apps/notegen-desktop/zigdesk.json`

- `devUrl = http://localhost:5173`
- `beforeDevCommand = pnpm dev`

### 2. 生成 dev session 与 helper 脚本

在仓库根目录执行：

```text
zig-out/bin/zigdesk dev apps/notegen-desktop
```

当前会生成：

- `.zigdesk/generated/`
- `src/generated/`
- `target/zigdesk/dev/session.json`
- `target/zigdesk/dev/start-frontend.cmd`
- `target/zigdesk/dev/start-frontend.sh`
- 对于已知 repo 内运行入口的项目，还会额外生成：
  - `target/zigdesk/dev/start-host.cmd`
  - `target/zigdesk/dev/start-host.sh`
- `target/zigdesk/dev/README.txt`

对于当前仓库里的 notegen 原型，host helper 会调用：

```text
zig build run-notegen-desktop-prototype
```

因此当前推荐顺序是：

1. 先启动前端 dev server：`pnpm dev`
2. 再运行：`zig-out/bin/zigdesk dev apps/notegen-desktop`
3. 最后执行生成出来的 `start-host.cmd` / `start-host.sh`

### 3. 当前 dev 模式限制

`zigdesk dev` 现在已经不再只停在 session 生成阶段：

- 对于像 `apps/notegen-desktop` 这样在仓库里已有已知运行入口的项目，会额外写出 host helper 脚本
- 但 frontend dev server 的生命周期仍由开发者自己控制
- 也就是说，它已经补上了“如何启动宿主”的缺口，但**还不是完整的一条命令开发闭环**

## 当前推荐结论

如果你要稳定验证 notegen 原型，优先使用：

1. `pnpm build`
2. `zig build run-notegen-desktop-prototype`

如果你要继续补 `zigdesk dev` 链路，则应从 `packages/zigdesk-cli/src/dev.zig` 继续推进 host-run wiring。
