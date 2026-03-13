import { invoke, setupHostBridge } from '../../../web/packages/api/src/index'
import type { BridgeDiagnostic, InvokeResponseEnvelope } from '../../../web/packages/api/src/protocol'

type NotegenWindow = Window & {
  __ZIGDESK_HOST_DISPATCH__?: (message: string | InvokeResponseEnvelope) => void
  __ZIGDESK_BOOTSTRAP_READY__?: boolean
  __ZIGDESK_CURRENT_WINDOW_LABEL__?: string
  __ZIGDESK_SOURCE__?: string
}

type ShellElements = {
  runtimeState: HTMLElement | null
  output: HTMLElement | null
  metadataButton: HTMLButtonElement | null
  authorityButton: HTMLButtonElement | null
  statusPill: HTMLElement | null
}

const bridgeWindow = window as NotegenWindow
const app = document.getElementById('app')

if (!app) {
  throw new Error('missing #app root')
}

installInlineStyles()
app.innerHTML = renderShellMarkup()

const shell: ShellElements = {
  runtimeState: document.getElementById('runtime-state'),
  output: document.getElementById('output'),
  metadataButton: document.getElementById('meta-btn') as HTMLButtonElement | null,
  authorityButton: document.getElementById('authority-btn') as HTMLButtonElement | null,
  statusPill: document.getElementById('shell-status'),
}

const bridgeDiagnostics: BridgeDiagnostic['kind'][] = []

setupHostBridge({
  diagnostics(event) {
    bridgeDiagnostics.push(event.kind)
    append(`diag => ${event.kind}`)
  },
})

renderRuntimeState()
renderInitialOutput()

shell.metadataButton?.addEventListener('click', async () => {
  setShellStatus('Invoking app.getMetadata …')
  try {
    const data = await invoke('app.getMetadata')
    setShellStatus('Host reachable')
    append(`metadata => ${JSON.stringify(data, null, 2)}`)
  } catch (error) {
    setShellStatus('Host returned error', true)
    append(`error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  }
})

shell.authorityButton?.addEventListener('click', async () => {
  setShellStatus('Invoking window.show (expected deny) …')
  try {
    await invoke('window.show')
    setShellStatus('window.show unexpectedly succeeded', true)
    append('authority-check => unexpected success')
  } catch (error) {
    setShellStatus('Authority deny observed')
    appendAuthorityDiagnostics(error)
  }
})

function renderShellMarkup(): string {
  return `
    <div class="shell-root">
      <aside class="shell-sidebar">
        <div class="brand-block">
          <div class="brand-kicker">zigdesk prototype</div>
          <h1>NoteGen Desktop</h1>
          <p class="brand-copy">A focused local note workspace built on a single-window shell.</p>
        </div>

        <nav class="sidebar-nav">
          <button class="nav-item nav-item--active" type="button">Workspace</button>
          <button class="nav-item" type="button">Notes</button>
          <button class="nav-item" type="button">Editor</button>
          <button class="nav-item" type="button">Search</button>
        </nav>

        <div class="settings-entry">
          <div>
            <div class="settings-title">Settings</div>
            <div class="settings-copy">Theme, preferences, and workspace defaults.</div>
          </div>
          <button class="ghost-button" type="button">Open</button>
        </div>
      </aside>

      <main class="workspace-root">
        <header class="topbar">
          <div>
            <div class="topbar-kicker">Single-window app shell</div>
            <div class="topbar-title">Ready for workspace, list, editor, and settings flows</div>
          </div>
          <div class="topbar-actions">
            <span id="shell-status" class="status-pill">Waiting for host</span>
            <button id="meta-btn" class="primary-button" type="button">Invoke Metadata</button>
            <button id="authority-btn" class="ghost-button" type="button">Test Authority Deny</button>
          </div>
        </header>

        <section class="workspace-grid">
          <section class="panel panel--list">
            <div class="panel-header">
              <div>
                <div class="panel-kicker">Note list</div>
                <h2>Current workspace</h2>
              </div>
              <button class="ghost-button" type="button">New</button>
            </div>
            <div class="note-list">
              <article class="note-card note-card--active">
                <div class="note-card-title">Project Plan</div>
                <div class="note-card-meta">Updated just now</div>
              </article>
              <article class="note-card">
                <div class="note-card-title">Meeting Notes</div>
                <div class="note-card-meta">Ready for D3 list binding</div>
              </article>
              <article class="note-card">
                <div class="note-card-title">Research Queue</div>
                <div class="note-card-meta">Placeholder for search/results</div>
              </article>
            </div>
          </section>

          <section class="panel panel--editor">
            <div class="panel-header">
              <div>
                <div class="panel-kicker">Editor</div>
                <h2>Selected note</h2>
              </div>
              <button class="ghost-button" type="button">Save</button>
            </div>
            <div class="editor-surface">
              <div class="editor-title">Project Plan</div>
              <div class="editor-body">
                <p>This shell is intentionally layout-first.</p>
                <p>Next steps can bind workspace selection, note list loading, document reading, save feedback, and settings state into these regions without reshaping the page.</p>
              </div>
            </div>
          </section>
        </section>

        <section class="panel panel--runtime">
          <div class="panel-header panel-header--compact">
            <div>
              <div class="panel-kicker">Runtime</div>
              <h2>Host / bridge diagnostics</h2>
            </div>
          </div>
          <div id="runtime-state" class="runtime-state"></div>
          <pre id="output" class="runtime-output"></pre>
        </section>
      </main>
    </div>
  `
}

function renderRuntimeState(): void {
  if (!shell.runtimeState) {
    return
  }

  shell.runtimeState.textContent = [
    `bootstrapReady=${bridgeWindow.__ZIGDESK_BOOTSTRAP_READY__ === true}`,
    `windowLabel=${bridgeWindow.__ZIGDESK_CURRENT_WINDOW_LABEL__ ?? 'unknown'}`,
    `source=${bridgeWindow.__ZIGDESK_SOURCE__ ?? 'unknown'}`,
  ].join(' | ')
}

function renderInitialOutput(): void {
  append('single-window shell mounted')
  append('ready for D2 workspace UI, D3 note list binding, D4 editor binding, and D6 settings view')
  append(`diag-count=${bridgeDiagnostics.length}`)
}

function setShellStatus(message: string, isError = false): void {
  if (!shell.statusPill) {
    return
  }

  shell.statusPill.textContent = message
  shell.statusPill.classList.toggle('status-pill--error', isError)
}

function append(message: string): void {
  if (!shell.output) {
    return
  }

  shell.output.textContent += `${message}\n`
}

function safeParseJson(value: string | undefined): unknown {
  if (!value) {
    return undefined
  }

  try {
    return JSON.parse(value)
  } catch {
    return undefined
  }
}

function normalizeErrorPayload(error: unknown): unknown {
  if (error instanceof Error) {
    return {
      message: error.message,
      code: 'code' in error ? (error as Error & { code?: string }).code : undefined,
    }
  }

  return error
}

function appendAuthorityDiagnostics(error: unknown): void {
  const normalized = normalizeErrorPayload(error) as {
    message?: string
    code?: string
    details_json?: string
    detailsJson?: string
  }

  append(`authority-error => ${JSON.stringify(normalized, null, 2)}`)

  const detailsSource = normalized.details_json ?? normalized.detailsJson
  const parsed = typeof detailsSource === 'string' ? safeParseJson(detailsSource) : undefined
  if (parsed) {
    append(`authority-details => ${JSON.stringify(parsed, null, 2)}`)
  }
}

function installInlineStyles(): void {
  const style = document.createElement('style')
  style.textContent = `
    :root {
      color-scheme: dark;
      --bg: #07111f;
      --panel: rgba(15, 23, 42, 0.88);
      --panel-strong: #0f172a;
      --panel-soft: rgba(30, 41, 59, 0.76);
      --border: rgba(148, 163, 184, 0.16);
      --text: #e2e8f0;
      --muted: #94a3b8;
      --accent: #38bdf8;
      --accent-strong: #0ea5e9;
      --danger: #fb7185;
      --shadow: 0 24px 80px rgba(2, 8, 23, 0.45);
    }

    * {
      box-sizing: border-box;
    }

    body {
      margin: 0;
      min-height: 100vh;
      font-family: Inter, Arial, sans-serif;
      background:
        radial-gradient(circle at top left, rgba(14, 165, 233, 0.18), transparent 30%),
        radial-gradient(circle at bottom right, rgba(59, 130, 246, 0.16), transparent 26%),
        linear-gradient(135deg, #020617 0%, #07111f 48%, #0f172a 100%);
      color: var(--text);
    }

    button {
      font: inherit;
    }

    .shell-root {
      min-height: 100vh;
      display: grid;
      grid-template-columns: 280px 1fr;
    }

    .shell-sidebar {
      padding: 28px 22px;
      border-right: 1px solid var(--border);
      background: linear-gradient(180deg, rgba(15, 23, 42, 0.96), rgba(15, 23, 42, 0.86));
      display: flex;
      flex-direction: column;
      gap: 28px;
    }

    .brand-block h1,
    .panel-header h2 {
      margin: 0;
      font-size: 1.25rem;
    }

    .brand-kicker,
    .topbar-kicker,
    .panel-kicker {
      font-size: 0.72rem;
      letter-spacing: 0.14em;
      text-transform: uppercase;
      color: var(--accent);
      margin-bottom: 10px;
    }

    .brand-copy,
    .settings-copy,
    .note-card-meta,
    .runtime-state {
      color: var(--muted);
      line-height: 1.5;
    }

    .sidebar-nav {
      display: grid;
      gap: 10px;
    }

    .nav-item,
    .ghost-button,
    .primary-button {
      border-radius: 14px;
      border: 1px solid transparent;
      cursor: pointer;
      transition: transform 120ms ease, border-color 120ms ease, background 120ms ease;
    }

    .nav-item {
      text-align: left;
      padding: 13px 14px;
      color: var(--text);
      background: rgba(30, 41, 59, 0.42);
    }

    .nav-item--active {
      background: linear-gradient(135deg, rgba(56, 189, 248, 0.24), rgba(14, 165, 233, 0.12));
      border-color: rgba(56, 189, 248, 0.38);
    }

    .nav-item:hover,
    .ghost-button:hover,
    .primary-button:hover,
    .note-card:hover {
      transform: translateY(-1px);
    }

    .settings-entry,
    .panel,
    .note-card,
    .editor-surface {
      background: var(--panel);
      border: 1px solid var(--border);
      box-shadow: var(--shadow);
    }

    .settings-entry {
      margin-top: auto;
      padding: 16px;
      border-radius: 18px;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 16px;
    }

    .settings-title,
    .editor-title,
    .note-card-title,
    .topbar-title {
      font-weight: 600;
    }

    .ghost-button,
    .primary-button {
      padding: 10px 14px;
      color: var(--text);
      background: rgba(15, 23, 42, 0.7);
      border-color: var(--border);
    }

    .primary-button {
      background: linear-gradient(135deg, var(--accent), var(--accent-strong));
      color: #04111d;
      border-color: transparent;
      font-weight: 700;
    }

    .workspace-root {
      padding: 28px;
      display: grid;
      gap: 20px;
    }

    .topbar {
      display: flex;
      justify-content: space-between;
      gap: 20px;
      align-items: center;
    }

    .topbar-actions {
      display: flex;
      align-items: center;
      gap: 12px;
      flex-wrap: wrap;
    }

    .status-pill {
      padding: 9px 12px;
      border-radius: 999px;
      background: rgba(56, 189, 248, 0.14);
      border: 1px solid rgba(56, 189, 248, 0.22);
      color: #bae6fd;
      font-size: 0.9rem;
    }

    .status-pill--error {
      color: #fecdd3;
      background: rgba(251, 113, 133, 0.14);
      border-color: rgba(251, 113, 133, 0.24);
    }

    .workspace-grid {
      display: grid;
      grid-template-columns: minmax(280px, 360px) 1fr;
      gap: 20px;
      min-height: 420px;
    }

    .panel {
      border-radius: 22px;
      padding: 20px;
      display: flex;
      flex-direction: column;
      gap: 18px;
    }

    .panel--runtime {
      min-height: 200px;
    }

    .panel-header {
      display: flex;
      justify-content: space-between;
      align-items: center;
      gap: 16px;
    }

    .panel-header--compact {
      align-items: flex-start;
    }

    .note-list {
      display: grid;
      gap: 12px;
    }

    .note-card {
      padding: 15px;
      border-radius: 18px;
    }

    .note-card--active {
      border-color: rgba(56, 189, 248, 0.34);
      background: linear-gradient(135deg, rgba(56, 189, 248, 0.14), rgba(15, 23, 42, 0.82));
    }

    .editor-surface {
      flex: 1;
      border-radius: 20px;
      padding: 22px;
      background: linear-gradient(180deg, rgba(15, 23, 42, 0.96), rgba(15, 23, 42, 0.78));
      display: grid;
      gap: 16px;
    }

    .editor-body {
      color: #cbd5e1;
      line-height: 1.7;
      display: grid;
      gap: 12px;
    }

    .runtime-output {
      margin: 0;
      padding: 16px;
      border-radius: 16px;
      background: rgba(2, 6, 23, 0.85);
      color: #cbd5e1;
      white-space: pre-wrap;
      min-height: 96px;
      border: 1px solid rgba(148, 163, 184, 0.1);
    }

    @media (max-width: 1100px) {
      .shell-root {
        grid-template-columns: 1fr;
      }

      .shell-sidebar {
        border-right: 0;
        border-bottom: 1px solid var(--border);
      }

      .workspace-grid {
        grid-template-columns: 1fr;
      }
    }
  `
  document.head.appendChild(style)
}
