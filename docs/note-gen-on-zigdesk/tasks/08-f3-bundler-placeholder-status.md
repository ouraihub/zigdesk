# F3 bundler placeholder 状态说明

## 目的

明确当前 `zigdesk` bundler 输出里哪些已经是真产物，哪些仍然是 placeholder，并给出后续替换方向，避免把当前 `bundle` 能力误读成完整产品化打包链。

## 代码依据

- `packages/zigdesk-bundler/src/bundle.zig`
- `packages/zigdesk-cli/src/bundle_cmd.zig`
- `docs/note-gen-on-zigdesk/planning/01-source-based-overall-plan.md`

## 当前输出状态

| 输出 | 当前状态 | 代码证据 | 结论 |
|---|---|---|---|
| `frontend/` | 真实复制 build 输出 | `bundle.zig` line 45 | **真实产物** |
| `manifest.json` | 真实复制 resolved manifest | `bundle.zig` lines 39-43 | **真实产物** |
| `capabilities/` | 真实复制 resolved capabilities | `bundle.zig` lines 47-51 | **真实产物** |
| `permissions/` | 真实复制 resolved permissions | `bundle.zig` lines 53-57 | **真实产物** |
| `resources/` | source 存在则复制，否则写 `.keep` | `bundle.zig` lines 59, 84-104 | **半真实 / 允许 placeholder** |
| `sidecars/` | source 存在则复制，否则写 `.keep` | `bundle.zig` lines 60, 84-104 | **半真实 / 允许 placeholder** |
| `bin/<host-binary>` | 若 manifest 显式声明 `build.hostBinary` 且文件存在，则复制真实二进制；否则回退到兼容路径或 placeholder | `bundle.zig` host artifact sync + `bundle_cmd.zig` manifest-first host artifact resolution | **半真实 / 已开始替换** |
| `updater.json.url/signature/checksum` | 优先读取 manifest `bundle.updater.*`；未声明时逐字段回退 placeholder | `bundle.zig` updater fallback + `bundle_cmd.zig` manifest plumbing | **半真实 / 已开始替换** |

## 结论

当前 bundler 已经能产出“前端 + manifest/security 元数据 + 目录结构”的 **最小 dir bundle**，但仍然**不是完整产品分发物**。

当前仍剩两个关键缺口，但严重程度已经不同：

1. **宿主二进制打包已从“纯 placeholder”推进到“manifest 可声明 + notegen 兼容 fallback”，但还没有完整产品化**
2. **updater metadata 已从硬编码占位推进到 manifest 可声明，但仍不构成真实更新链路**

## 替换计划

### 1. host binary placeholder → 真实宿主产物

当前已落两小步：

- 项目现在可以在 `zigdesk.json` 中显式声明：

```json
{
  "build": {
    "hostBinary": "./dist/host/my-app.exe"
  }
}
```

- `zigdesk bundle` 会优先按 `project_dir` 解析 `build.hostBinary`
- 若该字段未声明，仍保留当前 notegen 原型的兼容 fallback
- 对 `apps/notegen-desktop` 这类仓库内已知运行入口项目，若 workspace 的 `zig-out/bin/` 中已有宿主产物，`zigdesk bundle` 会把真实宿主二进制复制进 `bundle/bin/`
- 若最终选中的宿主产物不存在，仍回退为 placeholder，避免伪装成“总能产出真实宿主”

后续替换方向：

- 让 bundler 不只依赖 manifest 中的静态路径，还能接入更完整的实际 host build artifact 描述/交接约定
- 需要先解决：
  - `build.hostBinary` 之外是否需要更结构化的宿主产物描述
  - 多平台命名 / 输出目录 / sidecar 约定
  - `zigdesk build` 与 `zigdesk bundle` 之间的宿主产物交接面

当前建议：**继续保守推进**，不要把“已知项目可复制真实宿主”夸大成“通用打包链已经完成”。

### 2. updater metadata placeholder → manifest-driven updater metadata

当前已落一小步：

- 项目现在可以在 `zigdesk.json` 中显式声明：

```json
{
  "bundle": {
    "updater": {
      "url": "https://downloads.example.com/app.zip",
      "signature": "release-signature",
      "checksum": "release-checksum"
    }
  }
}
```

- `zigdesk bundle` 会逐字段读取 `bundle.updater.url/signature/checksum`
- 若某个字段未声明，则仅该字段回退到当前 placeholder

后续替换方向：

- 引入真实 release metadata 来源，而不是手填 manifest
- 引入真实 checksum / signature 生成流程
- 明确 updater notes/versioning 与发布产物的绑定方式

当前建议：**继续保守推进**。这一步解决的是“别再硬编码 placeholder 字符串”，不是“更新系统已经可用”。

## 当前阶段建议

当前对 bundler 最合理的理解是：

> `zigdesk bundle` 已能优先使用 manifest 里的 `build.hostBinary`，updater 也已支持读取 manifest `bundle.updater`；但 updater 仍不是发布系统，宿主产物与更新元数据也都还没有完整产品化。

因此，当前阶段应该：

- 把它当作**更真实的可验证结构**，不是可分发安装包
- 在文档中明确 placeholder 范围
- 避免把 dir bundle 宣称为“完整打包链已经完成”
