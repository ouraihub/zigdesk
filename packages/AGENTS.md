# PACKAGES KNOWLEDGE BASE

## OVERVIEW
`packages/` is the main framework surface: nine Zig packages with clear package boundaries and a dependency graph declared in `../../build.zig`.

## STRUCTURE
```text
packages/
├── zigdesk-foundation/     # shared infrastructure: error/contracts/logging/validation
├── zigdesk-core/           # app-builder stage and internal orchestration
├── zigdesk-runtime/        # runtime contracts + bootstrap types
├── zigdesk-runtime-native/ # Windows + mock backend layer
├── zigdesk-authority/      # scope / policy / resolution logic
├── zigdesk-codegen/        # manifest/security/codegen helpers
├── zigdesk-cli/            # info/doctor/init/build/dev/bundle/plugin-new
├── zigdesk-plugins/        # built-in plugin adapters
└── zigdesk-bundler/        # bundle layer, intentionally small today
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Cross-package dependencies | `../../build.zig` | most reliable package graph |
| Shared base types | `zigdesk-foundation/src/root.zig` | dense export hub |
| Orchestration internals | `zigdesk-core/src/root.zig` | eight subdomains under `src/` |
| CLI entry/report types | `zigdesk-cli/src/root.zig` | command surface |
| Native backend state | `zigdesk-runtime-native/src/` | `windows/` and `mock/` |
| Event/channel/window runtime contract | `zigdesk-runtime/src/root.zig` | bootstrap + runtime types |
| Built-in plugins | `zigdesk-plugins/src/` | app/window/event/fs/http/... |

## CONVENTIONS
- Every package treats `src/root.zig` as the public package entry.
- `foundation` and `core` are the two most structurally dense packages; start there before spreading into smaller packages.
- Many smaller packages are flat: one root plus a handful of focused files. Avoid over-documenting those directories.
- Tests are colocated in Zig source files and surfaced through root `zig build test`.

## ANTI-PATTERNS
- Do not create one `AGENTS.md` per package by default; most packages are too small to justify it.
- Do not infer package direction from folder names alone; verify imports in `../../build.zig`.
- Do not bypass package root files when mapping public surface area.

## NOTES
- Child `AGENTS.md` exists only for the packages with dense internal subdomains: `zigdesk-foundation` and `zigdesk-core`.
