const app = document.getElementById('app')

if (!app) {
  throw new Error('missing #app root')
}

app.innerHTML = `
  <main>
    <h1>NoteGen Desktop Prototype</h1>
    <p class="muted">Independent product prototype on top of zigdesk.</p>
    <p id="runtime-state" class="muted"></p>
    <div>
      <button id="meta-btn">Invoke Metadata</button>
      <button id="authority-btn">Test Authority Deny</button>
    </div>
    <pre id="output"></pre>
  </main>
`

const runtimeState = document.getElementById('runtime-state')
const output = document.getElementById('output')
const metaBtn = document.getElementById('meta-btn')
const authorityBtn = document.getElementById('authority-btn')
const diagnostics = []
const pendingInvokes = new Map()

window.__ZIGDESK_HOST_DISPATCH__ = function hostDispatch(message) {
  const envelope = typeof message === 'string' ? safeParseJson(message) : message
  if (!envelope || typeof envelope !== 'object') {
    return
  }

  if (envelope.kind === 'response' && envelope.id) {
    reportDiagnostic('host.response_received')
    const pending = pendingInvokes.get(envelope.id)
    if (!pending) return
    pendingInvokes.delete(envelope.id)

    if (envelope.ok) {
      pending.resolve(envelope.data ?? safeParseJson(envelope.data_json))
    } else {
      pending.reject(envelope.error ?? { message: 'unknown invoke failure' })
    }
  }
}

reportDiagnostic('bootstrap.host_dispatch_installed')
if (window.__ZIGDESK_INTERNAL__) {
  reportDiagnostic('bootstrap.ready')
}

renderRuntimeState()
append(`diag-count=${diagnostics.length}`)

metaBtn?.addEventListener('click', async () => {
  try {
    const data = await invoke('app.getMetadata')
    append(`metadata => ${JSON.stringify(data)}`)
  } catch (error) {
    append(`error => ${JSON.stringify(normalizeErrorPayload(error))}`)
  }
})

authorityBtn?.addEventListener('click', async () => {
  try {
    await invoke('window.show')
    append('authority-check => unexpected success')
  } catch (error) {
    appendAuthorityDiagnostics(error)
  }
})

function renderRuntimeState() {
  runtimeState.textContent = [
    `bootstrapReady=${window.__ZIGDESK_BOOTSTRAP_READY__ === true}`,
    `windowLabel=${window.__ZIGDESK_CURRENT_WINDOW_LABEL__ ?? 'unknown'}`,
    `source=${window.__ZIGDESK_SOURCE__ ?? 'unknown'}`,
  ].join(' | ')
}

function append(message) {
  output.textContent += `${message}\n`
}

function reportDiagnostic(kind) {
  diagnostics.push(kind)
  append(`diag => ${kind}`)
}

function invoke(command, payload) {
  const bridge = window.__ZIGDESK_INTERNAL__
  if (!bridge || typeof bridge.postMessage !== 'function') {
    throw new Error('zigdesk internal bridge is not available')
  }

  const id = `req_${Date.now()}`
  reportDiagnostic('invoke.request_created')
  reportDiagnostic('invoke.message_posted')
  bridge.postMessage(JSON.stringify({
    id,
    kind: 'invoke',
    command,
    payload_json: payload === undefined ? undefined : JSON.stringify(payload),
  }))

  return new Promise((resolve, reject) => {
    pendingInvokes.set(id, { resolve, reject })
  })
}

function safeParseJson(value) {
  if (!value) {
    return undefined
  }

  try {
    return JSON.parse(value)
  } catch {
    return undefined
  }
}

function normalizeErrorPayload(error) {
  if (error instanceof Error) {
    return {
      message: error.message,
      code: 'code' in error ? error.code : undefined,
    }
  }

  return error
}

function appendAuthorityDiagnostics(error) {
  const normalized = normalizeErrorPayload(error)
  append(`authority-error => ${JSON.stringify(normalized)}`)

  const detailsSource = normalized?.details_json ?? normalized?.detailsJson
  const parsed = typeof detailsSource === 'string' ? safeParseJson(detailsSource) : undefined
  if (parsed) {
    append(`authority-details => ${JSON.stringify(parsed)}`)
  }
}
