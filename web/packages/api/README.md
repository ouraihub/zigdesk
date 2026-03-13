# @zigdesk/api

`@zigdesk/api` 是 `zigdesk` 的最小 Web SDK 骨架。

当前提供：

- `invoke`
- `emit`
- `listen`
- `once`
- `createChannel`
- `getCurrentWindow`
- `getAppMetadata`

它依赖运行时注入的：

- `window.__ZIGDESK_INTERNAL__`

当前阶段这是一个最小可扩展骨架，后续会继续补：

- 更严格的 envelope 类型
- 更完整的 channel 生命周期约束
- 更正式的打包与类型输出集成
