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
| `bin/<host-binary>` | 已知 repo 内项目且宿主产物存在时复制真实二进制；否则回退 placeholder | `bundle.zig` host artifact sync + `bundle_cmd.zig` known-project host artifact mapping | **半真实 / 已开始替换** |
| `updater.json.url` | `https://example.com/download/app.zip` | `bundle.zig` line 68 | **placeholder** |
| `updater.json.signature` | `placeholder-signature` | `bundle.zig` line 69 | **placeholder** |
| `updater.json.checksum` | `placeholder-checksum` | `bundle.zig` line 70 | **placeholder** |

## 结论

当前 bundler 已经能产出“前端 + manifest/security 元数据 + 目录结构”的 **最小 dir bundle**，但仍然**不是完整产品分发物**。

当前仍剩两个关键缺口，但严重程度已经不同：

1. **宿主二进制打包刚从“纯 placeholder”推进到“已知项目可复制真实产物”，但还没有通用化**
2. **updater metadata 仍是示意字段，不可用于真实更新链路**

## 替换计划

### 1. host binary placeholder → 真实宿主产物

当前已落一小步：

- 对 `apps/notegen-desktop` 这类仓库内已知运行入口项目，若 workspace 的 `zig-out/bin/` 中已有宿主产物，`zigdesk bundle` 会把真实宿主二进制复制进 `bundle/bin/`
- 若宿主产物不存在，仍回退为 placeholder，避免伪装成“总能产出真实宿主”

后续替换方向：

- 让 bundler 不再只支持 repo 内已知项目，而是接入更通用的实际 host build artifact 描述
- 需要先解决：
  - 项目宿主目标如何标准化暴露给 bundler
  - 多平台命名 / 输出目录 / sidecar 约定
  - `zigdesk build` 与 `zigdesk bundle` 之间的宿主产物交接面

当前建议：**继续保守推进**，不要把“已知项目可复制真实宿主”夸大成“通用打包链已经完成”。

### 2. updater metadata placeholder → 真实更新描述

后续替换方向：

- 引入真实下载地址
- 引入真实 checksum / signature 生成流程
- 明确 updater notes/versioning 来源

当前建议：**延期**。这不是 P1 MVP 的阻塞项，也不应在本阶段伪实现。

## 当前阶段建议

当前对 bundler 最合理的理解是：

> `zigdesk bundle` 已能为 notegen 这类已知 repo 项目产出“前端 + manifest/security + 真实宿主二进制”的更完整 dir bundle；但 updater 仍是 placeholder，而且 host artifact 复制还没有通用化。

因此，当前阶段应该：

- 把它当作**更真实的可验证结构**，不是可分发安装包
- 在文档中明确 placeholder 范围
- 避免把 dir bundle 宣称为“完整打包链已经完成”
