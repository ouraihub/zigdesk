# @ZIGDESK/API KNOWLEDGE BASE

## OVERVIEW
`web/packages/api/` is the minimal browser-side SDK skeleton for talking to the injected zigdesk host bridge.

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Public package exports | `package.json` | `.` and `./protocol` only |
| Runtime bridge API | `src/index.ts` | invoke/emit/listen/once/createChannel |
| Message/envelope types | `src/protocol.ts` | request/response/event/channel contracts |
| Current package scope | `README.md` | explicitly labels this as minimal skeleton |

## CONVENTIONS
- `protocol.ts` defines the wire-level TS types; `index.ts` layers helper behavior on top.
- The package assumes runtime injection of `window.__ZIGDESK_INTERNAL__` and optionally `__ZIGDESK_HOST_DISPATCH__`.
- The public surface is intentionally tiny and centered on bridge operations, not broad app utilities.

## ANTI-PATTERNS
- Do not assume a full SDK lifecycle or rich packaging story yet; README says stricter typing/output integration is still future work.
- Do not bypass `protocol.ts` when changing bridge envelope shapes.
- Do not depend on host bridge globals without checking their presence; `index.ts` guards this explicitly.

## NOTES
- This directory is small but distinct enough from the Zig packages to justify its own local guide.
