const status = document.getElementById('status')
const log = document.getElementById('log')
const runButton = document.getElementById('run-btn')

let nextRequestId = 1
let smokeReported = false
const pendingInvokes = new Map()
const eventListeners = new Map()
const diagnostics = []

function append(message) {
  log.textContent += `\n${message}`
}

function reportDiagnostic(kind) {
  diagnostics.push(kind)
  append(`diag => ${kind}`)
}

function safeParse(value) {
  if (typeof value !== 'string') return value
  try {
    return JSON.parse(value)
  } catch {
    return value
  }
}

function bridge() {
  return window.__ZIGDESK_INTERNAL__
}

function currentStateLines() {
  return [
    `bootstrapReady=${window.__ZIGDESK_BOOTSTRAP_READY__ === true}`,
    `windowLabel=${window.__ZIGDESK_CURRENT_WINDOW_LABEL__ ?? 'missing'}`,
    `source=${window.__ZIGDESK_SOURCE__ ?? 'missing'}`,
  ]
}

function renderStatus(extra) {
  status.textContent = [...currentStateLines(), extra ?? 'smoke=pending'].join('\n')
}

function dispatchHostMessage(message) {
  const payload = safeParse(message)
  append(`host => ${JSON.stringify(payload)}`)

  if (!payload || typeof payload !== 'object') {
    return
  }

  if (payload.kind === 'response' && payload.id) {
    reportDiagnostic('host.response_received')
    const pending = pendingInvokes.get(payload.id)
    if (!pending) return
    pendingInvokes.delete(payload.id)
    if (payload.ok) {
      pending.resolve(safeParse(payload.data_json))
    } else {
      const error = new Error(payload.error?.message ?? 'unknown invoke failure')
      error.code = payload.error?.code
      error.details_json = payload.error?.details_json
      error.detailsJson = payload.error?.details_json
      pending.reject(error)
    }
    return
  }

  if (payload.kind === 'event' && payload.name) {
    reportDiagnostic('host.event_received')
    const handlers = eventListeners.get(payload.name) ?? []
    const event = {
      name: payload.name,
      payload: safeParse(payload.payload_json),
      scope: payload.scope ?? 'global',
    }
    for (const handler of handlers) {
      handler(event)
    }
  }
}

window.__ZIGDESK_HOST_DISPATCH__ = dispatchHostMessage
reportDiagnostic('bootstrap.host_dispatch_installed')

function invoke(command, payload) {
  const internal = bridge()
  if (!internal?.postMessage) {
    throw new Error('zigdesk internal bridge is not available')
  }

  const id = `req_${nextRequestId++}`
  reportDiagnostic('invoke.request_created')
  reportDiagnostic('invoke.message_posted')
  internal.postMessage(JSON.stringify({
    id,
    kind: 'invoke',
    command,
    payload_json: payload === undefined ? undefined : JSON.stringify(payload),
  }))

  return new Promise((resolve, reject) => {
    pendingInvokes.set(id, { resolve, reject })
  })
}

function emitFrontendEvent(name, payload) {
  reportDiagnostic('event.request_created')
  reportDiagnostic('event.message_posted')
  return invoke('event.emit', {
    name,
    payload_json: payload === undefined ? undefined : JSON.stringify(payload),
  })
}

function onEvent(name, handler) {
  const handlers = eventListeners.get(name) ?? []
  handlers.push(handler)
  eventListeners.set(name, handlers)
}

async function postInternalEvent(name, payload) {
  const internal = bridge()
  if (!internal?.postMessage) return
  internal.postMessage(JSON.stringify({
    kind: 'event',
    name,
    payload_json: JSON.stringify(payload),
  }))
  append(`internal => ${name}`)
}

async function runSmoke() {
  smokeReported = false
  renderStatus('smoke=running')
  append('smoke => start')

  try {
    const metadata = await invoke('app.getMetadata')
    append(`metadata => ${JSON.stringify(metadata)}`)

    let authorityDetails
    let authorityError
    try {
      await invoke('window.show')
      append('authority-check => unexpected success')
    } catch (error) {
      const normalized = normalizeErrorPayload(error)
      authorityError = normalized
      authorityDetails = extractAuthorityDetails(normalized)
      append(`authority-error => ${JSON.stringify(normalized)}`)
      if (authorityDetails) {
        append(`authority-details => ${JSON.stringify(authorityDetails)}`)
      }
      if (!authorityDetails) {
        append('authority-details => missing')
      }
    }

    await emitFrontendEvent('hello.event', {
      from: 'hello-dev-smoke',
      transport: 'devUrl',
      authorityError,
      authorityDetails,
    })
  } catch (error) {
    append(`smoke failed => ${String(error)}`)
    renderStatus('smoke=failed')
    await postInternalEvent('hello.dev-smoke.failed', {
      message: error instanceof Error ? error.message : String(error),
    })
  }
}

onEvent('hello.event', async (event) => {
  append(`event => ${JSON.stringify(event.payload)}`)
  if (smokeReported) return
  smokeReported = true
  renderStatus('smoke=done')
  await postInternalEvent('hello.dev-smoke.done', {
    payload: event.payload,
    diagnostics,
    source: window.__ZIGDESK_SOURCE__ ?? 'missing',
    windowLabel: window.__ZIGDESK_CURRENT_WINDOW_LABEL__ ?? 'missing',
  })
})

runButton?.addEventListener('click', () => {
  void runSmoke()
})

renderStatus('smoke=pending')
window.addEventListener('load', () => {
  if (bridge()) {
    reportDiagnostic('bootstrap.ready')
  }
  renderStatus('smoke=starting')
  queueMicrotask(() => {
    void runSmoke()
  })
})

function normalizeErrorPayload(error) {
  if (error instanceof Error) {
    return {
      message: error.message,
      code: 'code' in error ? error.code : undefined,
      details_json: 'details_json' in error ? error.details_json : undefined,
      detailsJson: 'detailsJson' in error ? error.detailsJson : undefined,
    }
  }

  return error
}

function extractAuthorityDetails(normalized) {
  const raw = normalized?.details_json ?? normalized?.detailsJson
  if (typeof raw !== 'string') return undefined
  return safeParse(raw)
}
