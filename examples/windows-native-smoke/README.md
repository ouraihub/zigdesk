# Windows Native Smoke

这是用于验证 `zigdesk-runtime-native/windows` 的最小 smoke example。

目标：

- 验证 Windows native runtime 能创建窗口
- 验证 WebView2 loader / environment 入口能被检测
- 验证 environment/controller/settings callback 链骨架已准备
- 验证 bootstrap 与最小桥接状态已准备
- 验证 bundled frontend 会被解析成可加载的 `file:///.../index.html` 目标
- 验证注入脚本会写入 `__ZIGDESK_SOURCE__`、`__ZIGDESK_CURRENT_WINDOW_LABEL__` 与最小 `postMessage` bridge
- 验证 COM skeleton、bridge queue、smoke 启动链已串起来
- 验证真实 `WebMessageReceived -> Native IPC -> PostWebMessageAsJson` 往返已跑通

推荐验证顺序：

1. `zig build test`
2. `zig build run-windows-native-smoke`
3. 检查 `windows runtime` 的 smoke test 是否已断言 controller/webview/settings 状态
4. 参考 `src-zig/main.zig` 的最小启动链
5. 检查 `dist/index.html` 是否会显示 bootstrap 状态、窗口标签和解析后的 source
6. 观察宿主日志里是否出现 `windowsNativeSmoke.ping` 与 `windows-native-smoke.done`
7. 点击页面里的 `Start smoke invoke`，确认页面侧的最小 `postMessage` bridge 已被暴露
8. 检查 bridge 是否已记录 inbound/outbound queue 与 posted message

当前说明：

- 现在的自动 smoke roundtrip 已改成 bundled page 在 `load` 后自行触发，不再依赖宿主注入 fallback invoke
- 当前 smoke 页面已对齐共享 bridge diagnostics 语义，会把 bootstrap / invoke / host response 诊断随 `windows-native-smoke.done` 一起回传给宿主
- 如需肉眼查看窗口效果，可运行 `cmd /c "set ZIGDESK_SMOKE_KEEP_OPEN=1&& zig build run-windows-native-smoke"`，窗口会在 roundtrip 完成后保持打开，直到手动关闭
- 也可以直接运行 `zig build run-windows-native-smoke -- --keep-open`
- 现在还提供了 `zig build run-windows-native-smoke-preview`，会直接以保持窗口打开的方式运行
