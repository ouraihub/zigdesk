import {
  createChannel,
  dispatchHostMessage,
  emit,
  getCurrentWindow,
  getInternalBridge,
  invoke,
  listen,
  setupHostBridge,
} from '../../../web/packages/api/src/index'
import type { BridgeDiagnostic, ZigdeskInternalBridge } from '../../../web/packages/api/src/protocol'

type BootstrapWindow = Window & {
  __ZIGDESK_BOOTSTRAP_READY__?: boolean
  __ZIGDESK_CURRENT_WINDOW_LABEL__?: string
  __ZIGDESK_SOURCE__?: string
}

const bootstrapWindow = window as BootstrapWindow
const app = document.getElementById('app')

if (!app) {
  throw new Error('missing #app root')
}

app.innerHTML = `
  <main>
    <h1>Hello zigdesk</h1>
    <p>Minimal interactive example path.</p>
    <p id="runtime-state"></p>
    <div>
      <button id="meta-btn">Invoke Metadata</button>
      <button id="window-btn">Current Window</button>
      <button id="event-btn">Emit Event</button>
      <button id="channel-btn">Channel Demo</button>
    </div>
    <pre id="output"></pre>
  </main>
`

const runtimeState = document.getElementById('runtime-state') as HTMLParagraphElement
const output = document.getElementById('output') as HTMLPreElement
const smokeMode = new URLSearchParams(window.location.search).get('smoke') === '1'
const realHostBootstrap = bootstrapWindow.__ZIGDESK_BOOTSTRAP_READY__ === true
let smokeMetadata: { productName: string; version: string } | null = null
let smokeReported = false
const bridgeDiagnostics: BridgeDiagnostic['kind'][] = []

setupHostBridge({
  fallbackBridge: createHelloFallbackBridge(),
  diagnostics(event) {
    bridgeDiagnostics.push(event.kind)
    append(`diag => ${event.kind}`)
  },
})

renderRuntimeState()

void listen('hello.event', (event) => {
  append(`event => ${JSON.stringify(event.payload)}`)

  if (smokeMode && realHostBootstrap && !smokeReported) {
    smokeReported = true
    void postInternalEvent('hello.dev-smoke.done', {
      windowLabel: getCurrentWindow().label,
      metadata: smokeMetadata,
      payload: event.payload,
      diagnostics: bridgeDiagnostics,
      source: bootstrapWindow.__ZIGDESK_SOURCE__ ?? 'unknown',
    })
  }
})

document.getElementById('meta-btn')?.addEventListener('click', async () => {
  const result = await invoke<{ productName: string; version: string }>('app.getMetadata')
  append(`metadata => ${JSON.stringify(result)}`)
})

document.getElementById('window-btn')?.addEventListener('click', async () => {
  const current = getCurrentWindow()
  const result = await invoke<{ label: string }>('window.getCurrent')
  append(`window(${current.label}) => ${JSON.stringify(result)}`)
})

document.getElementById('event-btn')?.addEventListener('click', async () => {
  await emit('hello.event', { from: 'button' })
})

document.getElementById('channel-btn')?.addEventListener('click', () => {
  const channel = createChannel<{ step: number }>()
  channel.onData((chunk) => append(`channel data => ${JSON.stringify(chunk)}`))
  channel.onEnd(() => append('channel end'))

  dispatchHostMessage({
    kind: 'channel',
    channel_id: channel.id,
    sequence: 1,
    frame_kind: 'data',
    payload_type: 'json',
    payload_json: JSON.stringify({ step: 1 }),
  })

  dispatchHostMessage({
    kind: 'channel',
    channel_id: channel.id,
    sequence: 2,
    frame_kind: 'end',
    payload_type: 'json',
  })
})

if (smokeMode && realHostBootstrap) {
  queueMicrotask(() => {
    void runSmokeSequence()
  })
}

async function runSmokeSequence(): Promise<void> {
  try {
    append('smoke => start')
    smokeMetadata = await invoke<{ productName: string; version: string }>('app.getMetadata')
    append(`smoke metadata => ${JSON.stringify(smokeMetadata)}`)
    await emit('hello.event', { from: 'dev-smoke' })
  } catch (error) {
    append(`smoke failed => ${String(error)}`)
    await postInternalEvent('hello.dev-smoke.failed', {
      message: error instanceof Error ? error.message : String(error),
    })
  }
}

async function postInternalEvent(name: string, payload: unknown): Promise<void> {
  const bridge = getInternalBridge()
  if (typeof bridge.postMessage !== 'function') {
    return
  }

  await bridge.postMessage(JSON.stringify({
    kind: 'event',
    name,
    payload_json: JSON.stringify(payload),
  }))
  append(`internal event => ${name}`)
}

function renderRuntimeState(): void {
  runtimeState.textContent = [
    `bootstrapReady=${bootstrapWindow.__ZIGDESK_BOOTSTRAP_READY__ === true}`,
    `windowLabel=${bootstrapWindow.__ZIGDESK_CURRENT_WINDOW_LABEL__ ?? getCurrentWindow().label ?? 'unknown'}`,
    `source=${bootstrapWindow.__ZIGDESK_SOURCE__ ?? 'browser-fallback'}`,
  ].join(' | ')
}

function append(message: string): void {
  output.textContent += `${message}\n`
}

function createHelloFallbackBridge(): ZigdeskInternalBridge {
  return {
    postMessage(message) {
      const parsed = JSON.parse(message) as {
        kind: string
        id?: string
        command?: string
        name?: string
        channel_id?: string
        payload_json?: string
      }

      if (parsed.kind === 'invoke' && parsed.id) {
        queueMicrotask(() => {
          if (parsed.command === 'app.getMetadata') {
            dispatchHostMessage({
              id: parsed.id,
              kind: 'response',
              ok: true,
              data_json: JSON.stringify({ productName: 'Hello Example', version: '0.1.0' }),
            })
            return
          }

          if (parsed.command === 'window.getCurrent') {
            dispatchHostMessage({
              id: parsed.id,
              kind: 'response',
              ok: true,
              data_json: JSON.stringify({ label: 'main' }),
            })
            return
          }

          if (parsed.command === 'event.emit' || parsed.command === 'event.emitTo') {
            const payload = parsed.payload_json ? JSON.parse(parsed.payload_json) as {
              name: string
              payload_json?: string
            } : { name: 'hello.event' }

            dispatchHostMessage({
              id: parsed.id,
              kind: 'response',
              ok: true,
            })

            dispatchHostMessage({
              kind: 'event',
              name: payload.name,
              scope: 'global',
              payload_json: payload.payload_json ?? JSON.stringify({ echoed: true, source: 'hello-example' }),
            })
            return
          }

          dispatchHostMessage({
            id: parsed.id,
            kind: 'response',
            ok: false,
            error: {
              code: 'COMMAND_NOT_FOUND',
              message: `unknown command ${parsed.command}`,
            },
          })
        })
      }

      if (parsed.kind === 'cancel_channel') {
        append(`cancelled channel ${parsed.channel_id}`)
      }
    },
    getCurrentWindowLabel() {
      return 'main'
    },
  }
}
