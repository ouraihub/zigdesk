export type ZigdeskError = {
  code: string
  message: string
  details?: Record<string, unknown>
  details_json?: string
  retryable?: boolean
}

export type ZigdeskEvent<T = unknown> = {
  name: string
  scope: 'global' | 'window' | 'internal'
  targetWindowLabel?: string
  payload?: T
}

export type InvokeRequest = {
  id: string
  kind: 'invoke'
  command: string
  payload_json?: string
}

export type EventRequest = {
  kind: 'event'
  name: string
  scope?: 'global' | 'window'
  target_window_label?: string
  payload_json?: string
}

export type CancelChannelRequest = {
  kind: 'cancel_channel'
  channel_id: string
}

export type InvokeResponseEnvelope<T = unknown> = {
  id: string
  kind: 'response'
  ok: boolean
  data_json?: string
  error?: ZigdeskError
  data?: T
}

export type EventEnvelope = {
  kind: 'event'
  name: string
  scope?: 'global' | 'window' | 'internal'
  target_window_label?: string
  payload_json?: string
}

export type ChannelEnvelope = {
  kind: 'channel'
  channel_id: string
  sequence: number
  frame_kind: 'data' | 'error' | 'end'
  payload_type: 'json' | 'bytes'
  payload_json?: string
  error?: ZigdeskError
}

export type HostEnvelope<T = unknown> = InvokeResponseEnvelope<T> | EventEnvelope | ChannelEnvelope

export type Unlisten = () => void

export type ChannelHandle<T = unknown> = {
  id: string
  onData(cb: (chunk: T) => void): void
  onError(cb: (error: ZigdeskError) => void): void
  onEnd(cb: () => void): void
  cancel(): Promise<void>
}

export type HighLevelBridge = {
  invoke?<T = unknown>(request: Omit<InvokeRequest, 'kind'>): Promise<T>
  emit?(request: Omit<EventRequest, 'kind'>): Promise<void>
  cancelChannel?(request: Omit<CancelChannelRequest, 'kind'>): Promise<void>
  getCurrentWindowLabel?(): string | undefined
}

export type MessageBridge = {
  postMessage(message: string): void | Promise<void>
  getCurrentWindowLabel?(): string | undefined
}

export type ZigdeskInternalBridge = HighLevelBridge & Partial<MessageBridge>

export type BridgeDiagnosticKind =
  | 'bootstrap.host_dispatch_installed'
  | 'bootstrap.fallback_bridge_installed'
  | 'bootstrap.ready'
  | 'invoke.request_created'
  | 'invoke.bridge_invoke'
  | 'invoke.message_posted'
  | 'event.request_created'
  | 'event.bridge_emit'
  | 'event.message_posted'
  | 'channel.cancel_requested'
  | 'channel.cancel_bridge'
  | 'channel.cancel_message_posted'
  | 'host.response_received'
  | 'host.event_received'
  | 'host.channel_received'

export type BridgeDiagnostic = {
  kind: BridgeDiagnosticKind
  detail?: Record<string, unknown>
}

export type BootstrapSetupOptions = {
  fallbackBridge?: ZigdeskInternalBridge
  diagnostics?: (event: BridgeDiagnostic) => void
}

declare global {
  interface Window {
    __ZIGDESK_INTERNAL__?: ZigdeskInternalBridge
    __ZIGDESK_HOST_DISPATCH__?: (message: unknown) => void
  }
}
