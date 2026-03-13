# PROJECT KNOWLEDGE BASE

**Generated:** 2026-03-12 Asia/Shanghai
**Commit:** n/a (subdir is not a standalone git repo here)
**Branch:** n/a

## OVERVIEW
`zigdesk` is a Zig-first desktop framework workspace with one dominant core (`packages/`), a standalone product prototype (`apps/notegen-desktop/`), runnable examples, and a tiny TS web SDK.

Current repo reality matters more than roadmap language: some areas are still scaffold/minimal-path code, while `foundation`, `core`, Windows runtime smoke flow, and product-prototype wiring already have meaningful structure and tests.

## STRUCTURE
```text
zigdesk/
├── packages/               # main Zig framework packages; primary code surface
├── apps/notegen-desktop/   # standalone product prototype on top of zigdesk
├── examples/               # smallest runnable verification projects
├── web/packages/api/       # minimal browser-side SDK skeleton
├── docs/                   # source-based plans/design/rollout/tasks for note-gen-on-zigdesk
├── schemas/                # manifest / capability / permission schemas
├── fixtures/               # validation/security sample inputs
├── build.zig               # package wiring, tests, smoke steps, prototype run steps
└── build.zig.zon           # exported repo paths + Zig version floor
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Understand package graph | `build.zig` | Imports show dependency direction better than README |
| Shared infra types | `packages/zigdesk-foundation/` | error, envelope/contracts, logging, validation |
| App/runtime orchestration | `packages/zigdesk-core/` | command/window/state/event/channel/task/plugin/app |
| CLI behavior | `packages/zigdesk-cli/` | `info`, `doctor`, `init`, `build`, `dev`, `bundle` |
| Native runtime skeleton | `packages/zigdesk-runtime-native/` | `windows/` + `mock/` |
| Product prototype wiring | `apps/notegen-desktop/` | own manifest, own host entry, own capabilities/permissions |
| Minimal end-to-end example | `examples/hello/` | build/bundle/dev path |
| Windows smoke verification | `examples/windows-native-smoke/` | runtime-native validation path |
| Browser-side bridge contract | `web/packages/api/` | `protocol.ts` + `index.ts` |
| Planning before note-gen work | `docs/note-gen-on-zigdesk/` | read in documented order |

## CODE MAP
| Symbol / module | Type | Location | Role |
|-----------------|------|----------|------|
| `build()` | build entry | `build.zig` | wires modules, tests, examples, prototype steps |
| `zigdesk-foundation` | package hub | `packages/zigdesk-foundation/src/root.zig` | shared error/contracts/logging/validation |
| `zigdesk-core` | package hub | `packages/zigdesk-core/src/root.zig` | app-builder stage + registries/buses/hubs |
| `zigdesk-cli` | package hub | `packages/zigdesk-cli/src/root.zig` | repo-facing command layer |
| `runtime-native` | package hub | `packages/zigdesk-runtime-native/src/root.zig` | Windows + mock backends |
| `Host.run()` | product host entry | `apps/notegen-desktop/src-zig/host.zig` | assembles manifest, runtime, permissions, plugins |
| `invoke/emit/listen/createChannel` | TS API | `web/packages/api/src/index.ts` | browser-side bridge surface |

## CONVENTIONS
- Package public API is usually re-exported through `src/root.zig`; read root first, then descend into submodules.
- Most Zig tests are colocated in source files with `test "..."` blocks; `zig build test` is the broad repo check.
- `build.zig` is the real source of truth for what is wired today; README files often describe intent and verification flow.
- Product/example directories own their own `zigdesk.json`, `capabilities/`, `permissions/`, host entry, and often a checked-in minimal `dist/`.
- Docs under `docs/note-gen-on-zigdesk/` are sequenced intentionally: planning → design → rollout → tasks.

## EXECUTION DISCIPLINE
- Treat the todo/plan panel as a first-class execution surface, not a delayed summary.
- On every phase transition, update todo state immediately.
- Never leave a task in `exploration` once actual implementation has started.
- Split Oracle-wait state from parallel prewarm/progress state; do not collapse them into one todo.
- Mark tasks `completed` immediately after the actual work or verification is complete; do not batch status updates later.
- If implementation continues while background review/exploration is running, reflect both explicitly in the todo list.
- If session/editor instability is observed, write the current implementation state into repo docs before proceeding further.

## ANTI-PATTERNS (THIS PROJECT)
- Do not treat roadmap-ish text as proof that a subsystem is productized; verify current code paths in `build.zig` and package roots.
- Do not jump straight into `docs/.../tasks/` and skip planning/design; the docs explicitly warn against this.
- Do not treat checked-in example/prototype `dist/` assets as a finished production packaging pipeline.
- Do not spread knowledge into every tiny package directory; only the structurally dense areas get child `AGENTS.md`.
- Do not let actual execution get ahead of the todo/plan panel state.
- Do not leave the panel showing `waiting` when implementation or prewarm work is already underway.

## UNIQUE STYLES
- Many directories are “minimal runnable path” skeletons rather than broad frameworks; verify what is intentionally thin.
- README language is pragmatic and stage-aware: current goal, current verification path, current non-goals.
- `build.zig` exposes named smoke/prototype steps, so executable workflows are part of repo documentation.

## COMMANDS
```bash
zig build test
zig build run-windows-native-smoke
zig build run-windows-native-smoke-preview
zig build run-notegen-desktop-prototype
zig-out/bin/zigdesk build examples/hello
zig-out/bin/zigdesk bundle examples/hello
zig-out/bin/zigdesk dev examples/hello
```

## NOTES
- `build.zig.zon` exports `examples`, `fixtures`, `packages`, `schemas`, and `web`; those are first-class repo surfaces.
- This checkout is not itself a git root in the current environment, so branch/commit metadata is unavailable here.
- Ignore `.zig-cache/` and generated `target/`-style outputs during analysis; they dominate counts but are not authoring surfaces.
