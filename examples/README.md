# Examples

本目录存放 `zigdesk` 的最小可运行示例。

当前示例：

- `examples/hello`：最小桌面项目路径，包含 `zigdesk.json`、前端入口、`dist/` 占位产物、权限文件
- `examples/windows-native-smoke`：Windows native runtime 的最小 smoke example

推荐运行方式：

```text
zig-out/bin/zigdesk build examples/hello
zig-out/bin/zigdesk bundle examples/hello
zig-out/bin/zigdesk dev examples/hello
```
