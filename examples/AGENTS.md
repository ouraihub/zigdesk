# EXAMPLES KNOWLEDGE BASE

## OVERVIEW
`examples/` contains the smallest runnable verification projects for zigdesk features, not polished sample apps.

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Minimal build/bundle/dev path | `hello/` | repo’s canonical tiny end-to-end example |
| Windows runtime smoke path | `windows-native-smoke/` | focused native runtime verification |
| Example command entrypoints | `README.md` | points to `zig-out/bin/zigdesk ...` commands |

## CONVENTIONS
- Example directories usually own `zigdesk.json`, permissions/capabilities, host entry, and tiny frontend assets.
- `hello/` is for broad path validation; `windows-native-smoke/` is for targeted native-runtime assertions.
- Example READMEs document the intended verification sequence; follow them literally.

## ANTI-PATTERNS
- Do not treat examples as product templates; they are narrow verification scaffolds.
- Do not infer finished packaging/build UX from checked-in example `dist/` placeholders.
- Do not skip the documented smoke order in `windows-native-smoke/README.md` when debugging runtime-native behavior.

## NOTES
- `hello/` demonstrates `app.getMetadata`, current window access, event roundtrip, and channel flow.
- `windows-native-smoke/` documents both automated and keep-open preview flows.
