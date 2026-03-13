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
    </div>
    <pre id="output"></pre>
  </main>
`

const runtimeState = document.getElementById('runtime-state')
const output = document.getElementById('output')
const metaBtn = document.getElementById('meta-btn')

window.__ZIGDESK_HOST_DISPATCH__ = window.__ZIGDESK_HOST_DISPATCH__ || function (message) {
  const envelope = typeof message === 'string' ? JSON.parse(message) : message
  if (!envelope || envelope.kind !== 'response') return

  if (envelope.ok) {
    const data = envelope.data ?? (envelope.data_json ? JSON.parse(envelope.data_json) : undefined)
    append(`metadata => ${JSON.stringify(data)}`)
    return
  }

  append(`error => ${JSON.stringify(envelope.error ?? {})}`)
}

renderRuntimeState()

metaBtn?.addEventListener('click', async () => {
  const bridge = window.__ZIGDESK_INTERNAL__
  if (!bridge || typeof bridge.postMessage !== 'function') {
    append('internal bridge unavailable')
    return
  }

  await bridge.postMessage(JSON.stringify({
    id: `req_${Date.now()}`,
    kind: 'invoke',
    command: 'app.getMetadata',
  }))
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
