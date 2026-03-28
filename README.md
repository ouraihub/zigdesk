# zigdesk

`zigdesk` 是一个面向桌面应用的 Zig-first 框架实验仓库。

当前仓库已经不再只是底座骨架，而是同时包含：

- `packages/` 下的框架核心包（foundation / core / runtime / authority / cli / bundler / plugins）
- `examples/` 下的最小可运行示例
- `apps/notegen-desktop/` 下的独立产品原型
- `web/packages/api/` 下的最小前端桥接 SDK

## 快速开始

### 1. 跑基础测试

```text
zig build test
```

### 2. 跑 notegen 原型

```text
cd apps/notegen-desktop
pnpm install
pnpm build
cd ../../
zig build run-notegen-desktop-prototype
```

### 3. 看框架使用文档

- `docs/framework/01-using-zigdesk.md`
- `docs/framework/02-trace-propagation.md`
- `docs/framework/03-mes-backend-log-alignment.md`

## 仓库结构

```text
zigdesk/
├── packages/               # 框架主代码面
├── apps/notegen-desktop/   # 独立产品原型
├── examples/               # 最小验证项目
├── web/packages/api/       # 浏览器侧桥接 SDK
├── docs/                   # 规划、设计、框架使用文档
├── schemas/                # manifest/capability/permission schema
└── build.zig               # 构建、测试、运行入口
```

## 当前最值得看的入口

- 框架怎么组装：`packages/zigdesk-core/src/app/app.zig`
- 框架能力总入口：`packages/zigdesk-foundation/src/root.zig`
- 原生运行时：`packages/zigdesk-runtime-native/src/windows/runtime.zig`
- 前端桥接 SDK：`web/packages/api/src/index.ts`
- 独立产品原型：`apps/notegen-desktop/README.md`

## 当前状态

当前仓库已经具备：

- 单窗口 bundled 桌面应用运行能力
- 权限 / capability 校验链路
- 命令、事件、channel 基础桥接
- notegen 原型的 workspace / notes / search / settings 闭环
- foundation logger 接入 notegen 启动链
- invoke → runtime → core → command 的 trace-id 传播基础

如果你要从“怎么用这个框架”开始，而不是先读产品专题，请直接从：

- `docs/framework/01-using-zigdesk.md`

开始。
