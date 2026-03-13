# NOTEGEN-DESKTOP PROTOTYPE KNOWLEDGE BASE

## OVERVIEW
`apps/notegen-desktop/` is a standalone product prototype on top of zigdesk, not a full NoteGen port.

## STRUCTURE
```text
notegen-desktop/
├── zigdesk.json
├── capabilities/
├── permissions/
├── src-zig/      # host side
├── src/          # minimal frontend source
└── dist/         # checked-in minimal bundled artifact
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Product goal / non-goal | `README.md` | explicitly says this is not full note-gen |
| Host entry | `src-zig/host.zig` | assembles manifest, runtime, plugins, commands |
| Host module map | `src-zig/root.zig` | commands/workspace/notes/settings/search |
| Product manifest | `zigdesk.json` | app definition |
| Permission model | `capabilities/`, `permissions/` | product-local auth surface |
| Minimal frontend shell | `src/`, `dist/` | smallest web side for bundled run |

## CONVENTIONS
- This directory owns its own manifest, capabilities, permissions, host entry, and frontend shell.
- `src-zig/root.zig` exposes product-level modules; `host.zig` is the integration spine.
- Runtime path is bundled-window first; README points to `zig build run-notegen-desktop-prototype` as the canonical verification path.

## ANTI-PATTERNS
- Do not treat this directory as “full note-gen in Zig”; the README explicitly marks that as a non-goal today.
- Do not assume `dist/` is produced by a finished product pipeline; it is a checked-in minimal static artifact for stable verification.
- Do not move product-specific permissions/capabilities back into repo root; this app is intentionally self-contained.

## NOTES
- `host.zig` currently proves command catalog assembly, manifest loading, permission loading, plugin setup, and bundled launch flow.
