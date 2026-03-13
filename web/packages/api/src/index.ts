import type {
  BootstrapSetupOptions,
  CancelChannelRequest,
  ChannelEnvelope,
  BridgeDiagnostic,
  ChannelHandle,
  EventEnvelope,
  EventRequest,
  HighLevelBridge,
  HostEnvelope,
  InvokeRequest,
  InvokeResponseEnvelope,
  MessageBridge,
  Unlisten,
  ZigdeskError,
  ZigdeskEvent,
  ZigdeskInternalBridge,
} from './protocol'

export type {
  BootstrapSetupOptions,
  CancelChannelRequest,
  BridgeDiagnostic,
  ChannelEnvelope,
  ChannelHandle,
  EventEnvelope,
  EventRequest,
  HostEnvelope,
  InvokeRequest,
  InvokeResponseEnvelope,
  Unlisten,
  ZigdeskError,
  ZigdeskEvent,
  ZigdeskInternalBridge,
} from './protocol'

type EventHandler = (event: ZigdeskEvent) => void

type ChannelRecord = {
  onDataHandlers: Set<(chunk: unknown) => void>
  onErrorHandlers: Set<(error: ZigdeskError) => void>
  onEndHandlers: Set<() => void>
}

type PendingInvoke = {
  resolve: (value: unknown) => void
  reject: (error: Error & ZigdeskError) => void
}

const eventListeners = new Map<string, Set<EventHandler>>()
const channelRegistry = new Map<string, ChannelRecord>()
const pendingInvokes = new Map<string, PendingInvoke>()
let diagnosticsHandler: ((event: BridgeDiagnostic) => void) | undefined

export function getInternalBridge(): ZigdeskInternalBridge {
  const bridge = window.__ZIGDESK_INTERNAL__
  if (!bridge) {
    throw createError({
      code: 'IPC_INVALID_MESSAGE',
      message: 'zigdesk internal bridge is not available',
    })
  }
  return bridge
}

export function installInternalBridge(bridge: ZigdeskInternalBridge): void {
  window.__ZIGDESK_INTERNAL__ = bridge
}

export function installHostDispatch(): void {
  window.__ZIGDESK_HOST_DISPATCH__ = dispatchHostMessage
  reportDiagnostic('bootstrap.host_dispatch_installed')
}

export function setupHostBridge(options: BootstrapSetupOptions = {}): ZigdeskInternalBridge {
  diagnosticsHandler = options.diagnostics
  installHostDispatch()

  if (!window.__ZIGDESK_INTERNAL__ && options.fallbackBridge) {
    installInternalBridge(options.fallbackBridge)
    reportDiagnostic('bootstrap.fallback_bridge_installed')
  }

  const bridge = getInternalBridge()
  reportDiagnostic('bootstrap.ready', {
    hasInvoke: typeof bridge.invoke === 'function',
    hasEmit: typeof bridge.emit === 'function',
    hasPostMessage: typeof bridge.postMessage === 'function',
  })
  return bridge
}

export async function invoke<T = unknown>(command: string, payload?: unknown): Promise<T> {
  const bridge = getInternalBridge()
  const request: InvokeRequest = {
    id: nextRequestId(),
    kind: 'invoke',
    command,
    payload_json: payload === undefined ? undefined : JSON.stringify(payload),
  }
  reportDiagnostic('invoke.request_created', { command })

  try {
    if (typeof bridge.invoke === 'function') {
      reportDiagnostic('invoke.bridge_invoke', { command })
      return await bridge.invoke<T>({
        id: request.id,
        command: request.command,
        payload_json: request.payload_json,
      })
    }

    if (typeof bridge.postMessage === 'function') {
      return await invokeOverMessageBridge<T>(bridge as MessageBridge, request)
    }

    throw createError({
      code: 'IPC_INVALID_MESSAGE',
      message: 'zigdesk internal bridge does not support invoke',
    })
  } catch (error) {
    throw normalizeError(error)
  }
}

export async function emit(
  name: string,
  payload?: unknown,
  options?: {
    scope?: 'global' | 'window'
    targetWindowLabel?: string
  },
): Promise<void> {
  const bridge = getInternalBridge()
  const request: EventRequest = {
    kind: 'event',
    name,
    scope: options?.scope,
    target_window_label: options?.targetWindowLabel,
    payload_json: payload === undefined ? undefined : JSON.stringify(payload),
  }
  reportDiagnostic('event.request_created', {
    name,
    scope: request.scope ?? 'global',
  })

  try {
    if (typeof bridge.emit === 'function') {
      reportDiagnostic('event.bridge_emit', { name })
      await bridge.emit({
        name: request.name,
        scope: request.scope,
        target_window_label: request.target_window_label,
        payload_json: request.payload_json,
      })
      return
    }

    if (typeof bridge.postMessage === 'function') {
      const invokeRequest: InvokeRequest = {
        id: nextRequestId(),
        kind: 'invoke',
        command: request.target_window_label ? 'event.emitTo' : 'event.emit',
        payload_json: JSON.stringify(
          request.target_window_label
            ? {
                name: request.name,
                target_window_label: request.target_window_label,
                payload_json: request.payload_json,
              }
            : {
                name: request.name,
                payload_json: request.payload_json,
              },
        ),
      }
      reportDiagnostic('event.message_posted', {
        name,
        command: invokeRequest.command,
      })
      await invokeOverMessageBridge<void>(bridge as MessageBridge, invokeRequest)
      return
    }

    throw createError({
      code: 'IPC_INVALID_MESSAGE',
      message: 'zigdesk internal bridge does not support emit',
    })
  } catch (error) {
    throw normalizeError(error)
  }
}

export async function listen<T = unknown>(name: string, handler: (event: ZigdeskEvent<T>) => void): Promise<Unlisten> {
  const handlers = eventListeners.get(name) ?? new Set<EventHandler>()
  const wrapped: EventHandler = (event) => handler(event as ZigdeskEvent<T>)
  handlers.add(wrapped)
  eventListeners.set(name, handlers)

  return () => {
    const current = eventListeners.get(name)
    if (!current) return
    current.delete(wrapped)
    if (current.size === 0) {
      eventListeners.delete(name)
    }
  }
}

export async function once<T = unknown>(name: string, handler: (event: ZigdeskEvent<T>) => void): Promise<Unlisten> {
  let unlisten: Unlisten = () => {}
  unlisten = await listen<T>(name, (event) => {
    unlisten()
    handler(event)
  })
  return unlisten
}

export function createChannel<T = unknown>(): ChannelHandle<T> {
  const id = nextChannelId()
  const record: ChannelRecord = {
    onDataHandlers: new Set(),
    onErrorHandlers: new Set(),
    onEndHandlers: new Set(),
  }
  channelRegistry.set(id, record)

  return {
    id,
    onData(cb) {
      record.onDataHandlers.add(cb as (chunk: unknown) => void)
    },
    onError(cb) {
      record.onErrorHandlers.add(cb)
    },
    onEnd(cb) {
      record.onEndHandlers.add(cb)
    },
    async cancel() {
      const bridge = getInternalBridge()
      const request: CancelChannelRequest = {
        kind: 'cancel_channel',
        channel_id: id,
      }
      reportDiagnostic('channel.cancel_requested', { channelId: id })

      try {
        if (typeof bridge.cancelChannel === 'function') {
          reportDiagnostic('channel.cancel_bridge', { channelId: id })
          await bridge.cancelChannel({ channel_id: id })
        } else if (typeof bridge.postMessage === 'function') {
          reportDiagnostic('channel.cancel_message_posted', { channelId: id })
          await bridge.postMessage(JSON.stringify(request))
        } else {
          throw createError({
            code: 'IPC_INVALID_MESSAGE',
            message: 'zigdesk internal bridge does not support channel cancel',
          })
        }
      } catch (error) {
        throw normalizeError(error)
      }
    },
  }
}

export function getCurrentWindow(): { label?: string } {
  const bridge = window.__ZIGDESK_INTERNAL__
  return {
    label: bridge?.getCurrentWindowLabel?.(),
  }
}

export async function getAppMetadata<T = unknown>(): Promise<T> {
  return invoke<T>('app.getMetadata')
}

export function __dispatchResponseFromHost<T = unknown>(envelope: InvokeResponseEnvelope<T>): void {
  reportDiagnostic('host.response_received', {
    id: envelope.id,
    ok: envelope.ok,
  })
  const pending = pendingInvokes.get(envelope.id)
  if (!pending) return

  pendingInvokes.delete(envelope.id)

  if (envelope.ok) {
    pending.resolve(envelope.data ?? safeParseJson(envelope.data_json))
    return
  }

  pending.reject(normalizeError(envelope.error ?? {
    code: 'IPC_INVALID_MESSAGE',
    message: 'missing error payload in invoke response',
  }))
}

export function __dispatchEventFromHost(envelope: EventEnvelope): void {
  reportDiagnostic('host.event_received', {
    name: envelope.name,
    scope: envelope.scope ?? 'global',
  })
  const handlers = eventListeners.get(envelope.name)
  if (!handlers) return

  const event: ZigdeskEvent = {
    name: envelope.name,
    scope: envelope.scope ?? 'global',
    targetWindowLabel: envelope.target_window_label,
    payload: safeParseJson(envelope.payload_json),
  }

  for (const handler of handlers) {
    handler(event)
  }
}

export function __dispatchChannelFromHost(envelope: ChannelEnvelope): void {
  reportDiagnostic('host.channel_received', {
    channelId: envelope.channel_id,
    frameKind: envelope.frame_kind,
  })
  const record = channelRegistry.get(envelope.channel_id)
  if (!record) return

  if (envelope.frame_kind === 'data') {
    const payload = safeParseJson(envelope.payload_json)
    for (const handler of record.onDataHandlers) {
      handler(payload)
    }
    return
  }

  if (envelope.frame_kind === 'error') {
    const error = envelope.error ?? {
      code: 'IPC_CHANNEL_CLOSED',
      message: 'channel closed unexpectedly',
    }
    for (const handler of record.onErrorHandlers) {
      handler(error)
    }
    channelRegistry.delete(envelope.channel_id)
    return
  }

  for (const handler of record.onEndHandlers) {
    handler()
  }
  channelRegistry.delete(envelope.channel_id)
}

export function dispatchHostMessage(message: string | HostEnvelope): void {
  const envelope = parseHostEnvelope(message)
  if (!envelope) return

  switch (envelope.kind) {
    case 'response':
      __dispatchResponseFromHost(envelope)
      return
    case 'event':
      __dispatchEventFromHost(envelope)
      return
    case 'channel':
      __dispatchChannelFromHost(envelope)
      return
  }
}

export function __resetForTests(): void {
  eventListeners.clear()
  channelRegistry.clear()
  pendingInvokes.clear()
  diagnosticsHandler = undefined
}

async function invokeOverMessageBridge<T>(bridge: MessageBridge, request: InvokeRequest): Promise<T> {
  return await new Promise<T>((resolve, reject) => {
    pendingInvokes.set(request.id, {
      resolve: (value) => resolve(value as T),
      reject,
    })

    reportDiagnostic('invoke.message_posted', { command: request.command, id: request.id })

    Promise.resolve(bridge.postMessage(JSON.stringify(request))).catch((error) => {
      pendingInvokes.delete(request.id)
      reject(normalizeError(error))
    })
  })
}

function reportDiagnostic(kind: BridgeDiagnostic['kind'], detail?: Record<string, unknown>): void {
  diagnosticsHandler?.({ kind, detail })
}

function safeParseJson(payload?: string): unknown {
  if (!payload) return undefined
  try {
    return JSON.parse(payload)
  } catch {
    return payload
  }
}

function parseHostEnvelope(message: string | HostEnvelope): HostEnvelope | undefined {
  if (typeof message === 'string') {
    try {
      return JSON.parse(message) as HostEnvelope
    } catch {
      return undefined
    }
  }

  return message
}

function createError(input: ZigdeskError): Error & ZigdeskError {
  const error = new Error(input.message) as Error & ZigdeskError
  error.code = input.code
  error.details_json = input.details_json
  error.details = input.details ?? asRecord(safeParseJson(input.details_json) as unknown)
  error.retryable = input.retryable
  return error
}

function normalizeError(error: unknown): Error & ZigdeskError {
  if (typeof error === 'object' && error !== null && 'code' in error && 'message' in error) {
    return createError(error as ZigdeskError)
  }

  if (error instanceof Error) {
    return createError({
      code: 'IPC_INVALID_MESSAGE',
      message: error.message,
    })
  }

  return createError({
    code: 'IPC_INVALID_MESSAGE',
    message: String(error),
  })
}

function asRecord(value: unknown): Record<string, unknown> | undefined {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    return undefined
  }

  return value as Record<string, unknown>
}

function nextRequestId(): string {
  return `req_${Math.random().toString(36).slice(2, 10)}`
}

function nextChannelId(): string {
  return `ch_${Math.random().toString(36).slice(2, 10)}`
}
