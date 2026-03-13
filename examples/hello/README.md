# Hello Example

这是 `zigdesk` 的最小可运行路径示例。

当前可用于验证：

- `zigdesk build examples/hello`
- `zigdesk bundle examples/hello`
- `zigdesk dev examples/hello`

当前交互演示：

- `Invoke Metadata`：模拟调用 `app.getMetadata`
- `Current Window`：模拟调用 `window.getCurrent`
- `Emit Event`：演示 `event.emit` + host -> web 事件回流
- `Channel Demo`：演示最小 channel data/end 流

当前阶段一切片还额外验证：

- `@zigdesk/api` 统一安装 host dispatch / fallback bridge
- hello dev smoke 会把 bridge diagnostics 一并回传给宿主验证

目录说明：

- `zigdesk.json`：项目主配置
- `index.html`：dev 入口
- `capabilities/`：能力声明
- `permissions/`：权限声明
- `src-zig/`：宿主入口占位
- `src/`：前端源码
- `dist/`：最小静态产物占位
