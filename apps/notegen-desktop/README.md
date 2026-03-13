# notegen-desktop

这是基于 `zigdesk` 的独立产品原型目录。

当前目标不是完整 note-gen，而是先验证：

- 独立产品目录结构
- 独立宿主入口
- bundled 模式窗口启动
- `app.getMetadata` 调用闭环

## 当前目录

- `zigdesk.json`：产品原型 manifest
- `capabilities/`：能力声明
- `permissions/`：权限声明
- `src-zig/`：宿主入口
- `src/`：当前最小前端源码
- `dist/`：当前最小 bundled 静态产物

## 当前运行方式

在仓库根目录执行：

```text
zig build run-notegen-desktop-prototype
```

运行后会打开一个最小窗口，页面中可点击 `Invoke Metadata` 按钮验证宿主调用闭环。

## 说明

当前原型已经同时具备：

- 独立产品目录
- 独立宿主入口
- 源码侧最小前端壳
- bundled 侧最小静态产物
- 宿主运行时从项目自己的 `zigdesk.json`、`capabilities/`、`permissions/` 读取配置

当前 `dist/` 仍是 checked-in 的最小静态产物，用于在 `zigdesk` 现有开发链路尚未完全产品化前，先稳定验证独立产品原型。
