# ZIGDESK-CORE KNOWLEDGE BASE

## OVERVIEW
`zigdesk-core` is the orchestration package: app builder plus command, window, state, event, channel, task, and plugin subsystems.

## STRUCTURE
```text
zigdesk-core/
└── src/
    ├── app/
    ├── channel/
    ├── command/
    ├── event/
    ├── plugin/
    ├── state/
    ├── task/
    └── window/
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Public package surface | `src/root.zig` | maps all subsystems |
| App assembly | `src/app/` | `App`, `AppBuilder`, registrations |
| Command registry | `src/command/` | command handlers and scoped args |
| Window bookkeeping | `src/window/` | window registry + models |
| Shared state | `src/state/` | container / state entries |
| Event dispatch | `src/event/` | internal bus + frontend dispatcher |
| Channel flow | `src/channel/` | channel state/model/hub |
| Background task execution | `src/task/` | executor + completion handling |
| Plugin lifecycle | `src/plugin/` | plugin records and manager |

## CONVENTIONS
- Directory names under `src/` map directly to the exported namespaces in `src/root.zig`.
- `AppBuilder` is the integration point that pulls runtime, manifest, capabilities, permissions, commands, and plugins together.
- Registry/dispatcher/hub/container naming is meaningful here; preserve those boundaries instead of collapsing subsystems.
- Tests are colocated and frequently verify stage exports plus subsystem smoke paths.

## ANTI-PATTERNS
- Do not wire cross-cutting behavior straight into `root.zig`; keep logic in the subsystem directories and re-export from the root.
- Do not bypass registry/bus/hub abstractions with ad-hoc direct calls unless the existing subsystem shape clearly cannot express the flow.
- Do not assume `core` owns platform details; runtime-specific behavior belongs in runtime packages.

## NOTES
- This package is smaller in file count than `foundation`, but denser in architectural boundaries.
