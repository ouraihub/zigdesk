# DOCS KNOWLEDGE BASE

## OVERVIEW
`docs/` is the in-repo planning/design/task surface for zigdesk’s current productization work, especially `note-gen-on-zigdesk`.

## STRUCTURE
```text
docs/
├── README.md
└── note-gen-on-zigdesk/
    ├── planning/
    ├── design/
    ├── rollout/
    └── tasks/
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Reading order | `README.md` | links sequence for note-gen-on-zigdesk |
| Topic overview | `note-gen-on-zigdesk/README.md` | explains the four-question flow |
| Current-reality planning | `note-gen-on-zigdesk/planning/` | source-based assessment first |
| Technical design | `note-gen-on-zigdesk/design/` | boundaries, risks, non-goals |
| Rollout strategy | `note-gen-on-zigdesk/rollout/` | staged delivery plan |
| Execution tasks | `note-gen-on-zigdesk/tasks/` | downstream implementation cards/checklists |

## CONVENTIONS
- The docs are intentionally sequential: planning → design → rollout → tasks.
- They are written to prevent over-assuming current zigdesk maturity.
- Use docs to understand intended scope and non-goals before coding product-facing features.

## ANTI-PATTERNS
- Do not jump straight into `tasks/` and skip planning/design; the docs explicitly warn against it.
- Do not treat undocumented repo areas as stable just because a task card references them.
- Do not split implementation guidance from source reality; this docs tree is meant to stay source-based.

## NOTES
- This directory is small in file count but high in coordination value.
