import {
  __dispatchChannelFromHost,
  __dispatchEventFromHost,
  __dispatchResponseFromHost,
  createChannel,
  emit,
  installInternalBridge,
  invoke,
  listen,
} from '../../packages/api/src/index'

const output = document.getElementById('output') as HTMLPreElement

installInternalBridge({
  postMessage(message) {
    const parsed = JSON.parse(message) as { kind: string; id?: string; channel_id?: string; name?: string }

    if (parsed.kind === 'invoke' && parsed.id) {
      queueMicrotask(() => {
        __dispatchResponseFromHost({
          id: parsed.id,
          kind: 'response',
          ok: true,
          data_json: JSON.stringify({ pong: true }),
        })
      })
    }

    if (parsed.kind === 'event' && parsed.name) {
      queueMicrotask(() => {
        __dispatchEventFromHost({
          kind: 'event',
          name: parsed.name,
          scope: 'global',
          payload_json: JSON.stringify({ echoed: true }),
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
})

void listen('demo.event', (event) => {
  append(`event => ${JSON.stringify(event.payload)}`)
})

document.getElementById('invoke-btn')?.addEventListener('click', async () => {
  const result = await invoke<{ pong: boolean }>('app.getMetadata', { test: true })
  append(`invoke => ${JSON.stringify(result)}`)
})

document.getElementById('emit-btn')?.addEventListener('click', async () => {
  await emit('demo.event', { from: 'button' })
})

document.getElementById('channel-btn')?.addEventListener('click', () => {
  const channel = createChannel<{ step: number }>()
  channel.onData((chunk) => append(`channel data => ${JSON.stringify(chunk)}`))
  channel.onEnd(() => append('channel end'))

  __dispatchChannelFromHost({
    kind: 'channel',
    channel_id: channel.id,
    sequence: 1,
    frame_kind: 'data',
    payload_type: 'json',
    payload_json: JSON.stringify({ step: 1 }),
  })
  __dispatchChannelFromHost({
    kind: 'channel',
    channel_id: channel.id,
    sequence: 2,
    frame_kind: 'end',
    payload_type: 'json',
  })
})

function append(message: string): void {
  output.textContent += `${message}\n`
}
