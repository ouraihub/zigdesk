# ZIGDESK-FOUNDATION KNOWLEDGE BASE

## OVERVIEW
`zigdesk-foundation` is the shared infrastructure package: error model, contracts/envelopes, logging, and validation.

## STRUCTURE
```text
zigdesk-foundation/
└── src/
    ├── contracts/
    ├── error/
    ├── logging/
    └── validation/
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Public exports | `src/root.zig` | re-exports the whole package surface |
| Envelope/task contracts | `src/contracts/` | shared transport/task types |
| App error mapping | `src/error/` | codes, mapping, domain, app_error |
| Logger assembly | `src/logging/` | sink types, redaction, multi-sink, logger |
| Config/schema validation | `src/validation/` | rules, report, validator, adapters |
| Manifest/security adapters | `src/validation/adapters/` | manifest/capability/permission/scope |

## CONVENTIONS
- `src/root.zig` is the package hub and should expose any new public type added here.
- Subdomain roots (`logging/root.zig`, `validation/root.zig`, etc.) mirror the same pattern: import internals, then re-export public surface.
- Tests are not isolated into a separate tree; they live with the implementation and often verify export availability plus smoke behavior.
- Validation is split between generic rule/report primitives and repo-specific adapters under `validation/adapters/`.

## ANTI-PATTERNS
- Do not add a public type only in a leaf file and forget to thread it through submodule/root exports.
- Do not mix manifest/security-specific checks into generic validation primitives when an adapter layer already exists.
- Do not treat `logging/` as one file; the package is intentionally split across sink, record, redact, and logger concerns.

## NOTES
- This is one of the densest knowledge clusters in the repo and worth reading before touching runtime/core error or validation flows.
