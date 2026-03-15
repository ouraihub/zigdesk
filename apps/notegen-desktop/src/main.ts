import { invoke, setupHostBridge } from '../../../web/packages/api/src/index'
import type { BridgeDiagnostic, InvokeResponseEnvelope, ZigdeskError } from '../../../web/packages/api/src/protocol'

type NotegenWindow = Window & {
  __ZIGDESK_HOST_DISPATCH__?: (message: string | InvokeResponseEnvelope) => void
  __ZIGDESK_BOOTSTRAP_READY__?: boolean
  __ZIGDESK_CURRENT_WINDOW_LABEL__?: string
  __ZIGDESK_SOURCE__?: string
}

type ThemeName = 'light' | 'dark' | 'system'
type ViewName = 'workspace' | 'search' | 'settings'

type WorkspaceSnapshot = {
  rootPath: string | null
}

type RecentWorkspacesResponse = {
  recentWorkspaces: string[]
}

type SettingsSnapshot = {
  theme: ThemeName | null
  recentWorkspaces: string[]
}

type NoteSummary = {
  id: string
  path: string
  title: string
  updatedAt: number
  tags: string[]
  excerpt: string
}

type NoteDocument = {
  id: string
  path: string
  title: string
  body: string
  frontmatter: unknown
  updatedAt: number
}

type SaveResult = {
  updatedAt: number
}

type RenameResult = {
  previousPath: string
  path: string
}

type DeleteResult = {
  path: string
  deleted: boolean
}

type SearchRebuildResult = {
  rebuilt: boolean
  count: number
  strategy: string
}

type AppState = {
  activeView: ViewName
  theme: ThemeName | null
  settingsThemeDraft: ThemeName
  currentWorkspace: string | null
  workspaceInput: string
  recentWorkspaces: string[]
  notes: NoteSummary[]
  notesLoading: boolean
  notesError: string | null
  notesLastLoadedAt: number | null
  workspaceLoading: boolean
  selectedNotePath: string | null
  currentDocument: NoteDocument | null
  editorDraft: string
  editorDirty: boolean
  noteLoading: boolean
  noteError: string | null
  savePending: boolean
  saveMessage: string | null
  createTitle: string
  createPath: string
  createPending: boolean
  renamePathInput: string
  renamePending: boolean
  deletePending: boolean
  noteActionMessage: string | null
  noteActionIsError: boolean
  searchQuery: string
  searchResults: NoteSummary[]
  searchLoading: boolean
  searchRebuilding: boolean
  searchStatus: string | null
  searchError: string | null
  settingsSaving: boolean
  settingsStatus: string | null
  settingsIsError: boolean
}

type NoteDirectoryGroup = {
  directoryPath: string
  label: string
  notes: NoteSummary[]
}

type RefreshNotesOptions = {
  preserveSelection?: boolean
  openSelected?: boolean
  updateStatus?: boolean
  allowDiscardDirty?: boolean
}

type ShellElements = {
  runtimeState: HTMLElement
  output: HTMLElement
  metadataButton: HTMLButtonElement
  authorityButton: HTMLButtonElement
  statusPill: HTMLElement
  reloadStateButton: HTMLButtonElement
  workspaceNavButton: HTMLButtonElement
  searchNavButton: HTMLButtonElement
  settingsNavButton: HTMLButtonElement
  settingsSummary: HTMLElement
  workspaceView: HTMLElement
  searchView: HTMLElement
  settingsView: HTMLElement
  workspaceInput: HTMLInputElement
  workspaceConnectButton: HTMLButtonElement
  workspaceCurrent: HTMLElement
  notesRefreshButton: HTMLButtonElement
  notesSummary: HTMLElement
  recentWorkspaces: HTMLElement
  createTitleInput: HTMLInputElement
  createPathInput: HTMLInputElement
  createButton: HTMLButtonElement
  renamePathInput: HTMLInputElement
  renameButton: HTMLButtonElement
  deleteButton: HTMLButtonElement
  noteActionsStatus: HTMLElement
  notesList: HTMLElement
  editorEmpty: HTMLElement
  editorTitle: HTMLElement
  editorPath: HTMLElement
  editorMeta: HTMLElement
  editorTextarea: HTMLTextAreaElement
  saveButton: HTMLButtonElement
  saveStatus: HTMLElement
  searchInput: HTMLInputElement
  searchButton: HTMLButtonElement
  searchRebuildButton: HTMLButtonElement
  searchStatus: HTMLElement
  searchResults: HTMLElement
  themeSelect: HTMLSelectElement
  saveSettingsButton: HTMLButtonElement
  clearRecentsButton: HTMLButtonElement
  settingsStatus: HTMLElement
  settingsRecentList: HTMLElement
}

const bridgeWindow = window as NotegenWindow
const app = document.getElementById('app')

if (!(app instanceof HTMLElement)) {
  throw new Error('missing #app root')
}

const bridgeDiagnostics: BridgeDiagnostic['kind'][] = []
const timeFormatter = new Intl.DateTimeFormat('zh-CN', {
  month: '2-digit',
  day: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
})

const state: AppState = {
  activeView: 'workspace',
  theme: null,
  settingsThemeDraft: 'system',
  currentWorkspace: null,
  workspaceInput: '',
  recentWorkspaces: [],
  notes: [],
  notesLoading: false,
  notesError: null,
  notesLastLoadedAt: null,
  workspaceLoading: false,
  selectedNotePath: null,
  currentDocument: null,
  editorDraft: '',
  editorDirty: false,
  noteLoading: false,
  noteError: null,
  savePending: false,
  saveMessage: null,
  createTitle: '',
  createPath: '',
  createPending: false,
  renamePathInput: '',
  renamePending: false,
  deletePending: false,
  noteActionMessage: null,
  noteActionIsError: false,
  searchQuery: '',
  searchResults: [],
  searchLoading: false,
  searchRebuilding: false,
  searchStatus: '输入关键词后即可在当前工作区搜索。',
  searchError: null,
  settingsSaving: false,
  settingsStatus: null,
  settingsIsError: false,
}

installInlineStyles()
app.innerHTML = renderShellMarkup()

const shell: ShellElements = {
  runtimeState: mustElement('runtime-state'),
  output: mustElement('output'),
  metadataButton: mustButton('meta-btn'),
  authorityButton: mustButton('authority-btn'),
  statusPill: mustElement('shell-status'),
  reloadStateButton: mustButton('reload-state-btn'),
  workspaceNavButton: mustButton('nav-workspace'),
  searchNavButton: mustButton('nav-search'),
  settingsNavButton: mustButton('nav-settings'),
  settingsSummary: mustElement('settings-summary'),
  workspaceView: mustElement('workspace-view'),
  searchView: mustElement('search-view'),
  settingsView: mustElement('settings-view'),
  workspaceInput: mustInput('workspace-input'),
  workspaceConnectButton: mustButton('workspace-connect-btn'),
  workspaceCurrent: mustElement('workspace-current'),
  notesRefreshButton: mustButton('notes-refresh-btn'),
  notesSummary: mustElement('notes-summary'),
  recentWorkspaces: mustElement('recent-workspaces'),
  createTitleInput: mustInput('create-title-input'),
  createPathInput: mustInput('create-path-input'),
  createButton: mustButton('create-note-btn'),
  renamePathInput: mustInput('rename-path-input'),
  renameButton: mustButton('rename-note-btn'),
  deleteButton: mustButton('delete-note-btn'),
  noteActionsStatus: mustElement('note-actions-status'),
  notesList: mustElement('notes-list'),
  editorEmpty: mustElement('editor-empty'),
  editorTitle: mustElement('editor-title'),
  editorPath: mustElement('editor-note-path'),
  editorMeta: mustElement('editor-note-meta'),
  editorTextarea: mustTextArea('editor-textarea'),
  saveButton: mustButton('save-btn'),
  saveStatus: mustElement('editor-save-status'),
  searchInput: mustInput('search-input'),
  searchButton: mustButton('search-btn'),
  searchRebuildButton: mustButton('search-rebuild-btn'),
  searchStatus: mustElement('search-status'),
  searchResults: mustElement('search-results'),
  themeSelect: mustSelect('theme-select'),
  saveSettingsButton: mustButton('save-settings-btn'),
  clearRecentsButton: mustButton('clear-recents-btn'),
  settingsStatus: mustElement('settings-status'),
  settingsRecentList: mustElement('settings-recent-list'),
}

setupHostBridge({
  diagnostics(event) {
    bridgeDiagnostics.push(event.kind)
    append(`diag => ${event.kind}`)
  },
})

bindInteractions()
renderRuntimeState()
renderAll()
renderInitialOutput()
void bootstrapApp()

function bindInteractions(): void {
  shell.metadataButton.addEventListener('click', () => {
    void handleMetadataClick()
  })

  shell.authorityButton.addEventListener('click', () => {
    void handleAuthorityClick()
  })

  shell.reloadStateButton.addEventListener('click', () => {
    if (!confirmDiscardUnsavedChanges('重新加载状态')) {
      return
    }
    void bootstrapApp()
  })

  shell.workspaceNavButton.addEventListener('click', () => {
    switchView('workspace')
  })
  shell.searchNavButton.addEventListener('click', () => {
    switchView('search')
  })
  shell.settingsNavButton.addEventListener('click', () => {
    switchView('settings')
  })

  shell.workspaceInput.addEventListener('input', () => {
    state.workspaceInput = shell.workspaceInput.value
    renderWorkspaceControls()
  })

  shell.workspaceInput.addEventListener('keydown', (event) => {
    if (event.key !== 'Enter') {
      return
    }
    event.preventDefault()
    void connectWorkspaceFromInput()
  })

  shell.workspaceConnectButton.addEventListener('click', () => {
    void connectWorkspaceFromInput()
  })

  shell.notesRefreshButton.addEventListener('click', () => {
    if (!confirmDiscardUnsavedChanges('刷新笔记列表')) {
      return
    }

    void refreshNotes({
      preserveSelection: true,
      openSelected: state.currentDocument == null,
      updateStatus: true,
      allowDiscardDirty: true,
    })
  })

  shell.recentWorkspaces.addEventListener('click', (event) => {
    const target = event.target
    if (!(target instanceof Element)) {
      return
    }

    const button = target.closest('[data-workspace-path]')
    if (!(button instanceof HTMLButtonElement)) {
      return
    }

    const path = button.dataset.workspacePath
    if (!path) {
      return
    }

    state.workspaceInput = path
    renderWorkspaceControls()
    void connectWorkspace(path)
  })

  shell.createTitleInput.addEventListener('input', () => {
    state.createTitle = shell.createTitleInput.value
    renderNoteActions()
  })

  shell.createPathInput.addEventListener('input', () => {
    state.createPath = shell.createPathInput.value
    renderNoteActions()
  })

  shell.createButton.addEventListener('click', () => {
    void createNote()
  })

  shell.renamePathInput.addEventListener('input', () => {
    state.renamePathInput = shell.renamePathInput.value
    renderNoteActions()
  })

  shell.renameButton.addEventListener('click', () => {
    void renameCurrentNote()
  })

  shell.deleteButton.addEventListener('click', () => {
    void deleteCurrentNote()
  })

  shell.notesList.addEventListener('click', (event) => {
    const target = event.target
    if (!(target instanceof Element)) {
      return
    }

    const button = target.closest('[data-note-path]')
    if (!(button instanceof HTMLButtonElement)) {
      return
    }

    const path = button.dataset.notePath
    if (!path) {
      return
    }

    void openNote(path)
  })

  shell.editorTextarea.addEventListener('input', () => {
    state.editorDraft = shell.editorTextarea.value
    state.editorDirty = state.currentDocument !== null && state.editorDraft !== state.currentDocument.body

    if (state.editorDirty) {
      state.saveMessage = '有未保存修改'
    } else if (state.currentDocument) {
      state.saveMessage = `已同步到编辑器 · ${formatTimestamp(state.currentDocument.updatedAt)}`
    } else {
      state.saveMessage = null
    }

    renderEditor()
  })

  shell.saveButton.addEventListener('click', () => {
    void saveCurrentNote()
  })

  shell.searchInput.addEventListener('input', () => {
    state.searchQuery = shell.searchInput.value
    renderSearchView()
  })

  shell.searchInput.addEventListener('keydown', (event) => {
    if (event.key !== 'Enter') {
      return
    }
    event.preventDefault()
    void runSearch()
  })

  shell.searchButton.addEventListener('click', () => {
    void runSearch()
  })

  shell.searchRebuildButton.addEventListener('click', () => {
    void rebuildSearchIndex()
  })

  shell.searchResults.addEventListener('click', (event) => {
    const target = event.target
    if (!(target instanceof Element)) {
      return
    }

    const button = target.closest('[data-search-path]')
    if (!(button instanceof HTMLButtonElement)) {
      return
    }

    const path = button.dataset.searchPath
    if (!path) {
      return
    }

    if (!confirmDiscardUnsavedChanges('打开搜索结果')) {
      return
    }

    switchView('workspace')
    void openNote(path, { allowDiscardDirty: true })
  })

  shell.themeSelect.addEventListener('change', () => {
    const nextTheme = parseTheme(shell.themeSelect.value)
    state.settingsThemeDraft = nextTheme
    applyTheme(nextTheme)
    state.settingsStatus = '主题预览已切换，点击保存后会持久化。'
    state.settingsIsError = false
    renderSettingsView()
    renderSettingsSummary()
  })

  shell.saveSettingsButton.addEventListener('click', () => {
    void saveSettings()
  })

  shell.clearRecentsButton.addEventListener('click', () => {
    void clearRecentWorkspaces()
  })
}

async function bootstrapApp(): Promise<void> {
  state.workspaceLoading = true
  state.notesError = null
  state.noteError = null
  state.noteActionMessage = null
  state.searchError = null
  state.settingsStatus = null
  setShellStatus('正在加载工作区与设置…')
  renderAll()

  try {
    const [workspaceSnapshot, recentSnapshot, settingsSnapshot] = await Promise.all([
      invoke<WorkspaceSnapshot>('workspace.getCurrent'),
      invoke<RecentWorkspacesResponse>('workspace.listRecent'),
      invoke<SettingsSnapshot>('settings.get'),
    ])

    applySettingsSnapshot({
      theme: settingsSnapshot.theme,
      recentWorkspaces: recentSnapshot.recentWorkspaces.length > 0
        ? recentSnapshot.recentWorkspaces
        : settingsSnapshot.recentWorkspaces,
    })

    state.currentWorkspace = workspaceSnapshot.rootPath
    state.workspaceInput = workspaceSnapshot.rootPath ?? ''
    renderAll()

    if (state.currentWorkspace) {
      await refreshNotes({
        preserveSelection: false,
        openSelected: true,
        updateStatus: false,
        allowDiscardDirty: true,
      })
      setShellStatus('工作区已连接')
    } else {
      clearNoteState('选择一个工作区后即可加载笔记列表。')
      setShellStatus('请输入工作区路径后开始')
    }
  } catch (error) {
    setShellStatus('初始化失败', true)
    append(`bootstrap-error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  } finally {
    state.workspaceLoading = false
    renderAll()
  }
}

function switchView(view: ViewName): void {
  state.activeView = view
  renderNavigation()
}

async function handleMetadataClick(): Promise<void> {
  setShellStatus('Invoking app.getMetadata …')
  try {
    const data = await invoke('app.getMetadata')
    setShellStatus('Host reachable')
    append(`metadata => ${JSON.stringify(data, null, 2)}`)
  } catch (error) {
    setShellStatus('Host returned error', true)
    append(`error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  }
}

async function handleAuthorityClick(): Promise<void> {
  setShellStatus('Invoking window.show (expected deny) …')
  try {
    await invoke('window.show')
    setShellStatus('window.show unexpectedly succeeded', true)
    append('authority-check => unexpected success')
  } catch (error) {
    setShellStatus('Authority deny observed')
    appendAuthorityDiagnostics(error)
  }
}

async function connectWorkspaceFromInput(): Promise<void> {
  await connectWorkspace(state.workspaceInput)
}

async function connectWorkspace(rawPath: string): Promise<void> {
  const rootPath = rawPath.trim()
  if (rootPath.length === 0) {
    setShellStatus('请输入工作区路径', true)
    return
  }

  if (!confirmDiscardUnsavedChanges('切换工作区')) {
    return
  }

  state.workspaceLoading = true
  state.workspaceInput = rootPath
  setShellStatus('正在连接工作区…')
  renderWorkspaceControls()

  try {
    const snapshot = await invoke<WorkspaceSnapshot>('workspace.selectRoot', { rootPath })
    const nextRoot = snapshot.rootPath ?? rootPath

    state.currentWorkspace = nextRoot
    state.workspaceInput = nextRoot
    state.searchResults = []
    state.searchStatus = '工作区已切换，可重新执行搜索。'
    state.searchError = null
    state.saveMessage = null

    await persistRecentWorkspace(nextRoot)
    await refreshNotes({
      preserveSelection: false,
      openSelected: true,
      updateStatus: false,
      allowDiscardDirty: true,
    })

    setShellStatus('工作区已连接')
    append(`workspace.selectRoot => ${nextRoot}`)
  } catch (error) {
    setShellStatus('工作区连接失败', true)
    append(`workspace-error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  } finally {
    state.workspaceLoading = false
    renderAll()
  }
}

async function persistRecentWorkspace(rootPath: string): Promise<void> {
  const nextRecent = [rootPath, ...state.recentWorkspaces.filter((item) => item !== rootPath)].slice(0, 10)
  const snapshot = await invoke<SettingsSnapshot>('settings.set', {
    theme: state.theme,
    recentWorkspaces: nextRecent,
  })

  applySettingsSnapshot(snapshot)
}

async function refreshNotes(options: RefreshNotesOptions = {}): Promise<void> {
  if (!state.currentWorkspace) {
    clearNoteState('选择一个工作区后即可加载笔记列表。')
    renderAll()
    return
  }

  state.notesLoading = true
  state.notesError = null
  if (options.updateStatus !== false) {
    setShellStatus('正在加载笔记列表…')
  }
  renderNotesSummary()
  renderNotesList()

  try {
    const notes = await invoke<NoteSummary[]>('notes.list')
    state.notes = notes
    state.notesError = null
    state.notesLastLoadedAt = Date.now()

    const selectedPath = resolveSelectedPath(notes, options.preserveSelection === true)
    state.selectedNotePath = selectedPath

    if (notes.length === 0) {
      clearEditorForEmptyWorkspace()
      if (options.updateStatus !== false) {
        setShellStatus('当前工作区没有 Markdown 笔记')
      }
      return
    }

    if (!selectedPath) {
      clearNoteState('从左侧列表中选择一篇笔记。')
      if (options.updateStatus !== false) {
        setShellStatus('笔记列表已加载')
      }
      return
    }

    if (options.openSelected === false) {
      if (state.currentDocument && state.currentDocument.path !== selectedPath) {
        clearCurrentDocumentState('刷新后当前笔记已不在列表中，请重新选择。')
        if (options.updateStatus !== false) {
          setShellStatus('笔记列表已刷新，当前笔记已不在列表中')
        }
        renderNotesSummary()
        renderNotesList()
        renderEditor()
        renderNoteActions()
        return
      }

      if (options.updateStatus !== false) {
        setShellStatus('笔记列表已刷新')
      }
      renderNotesList()
      renderNoteActions()
      return
    }

    await openNote(selectedPath, {
      updateStatus: options.updateStatus !== false,
      allowDiscardDirty: options.allowDiscardDirty === true,
    })
  } catch (error) {
    state.notes = []
    state.notesError = extractErrorMessage(error)
    clearNoteState('无法加载笔记列表。')
    if (options.updateStatus !== false) {
      setShellStatus('笔记列表加载失败', true)
    }
    append(`notes.list.error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  } finally {
    state.notesLoading = false
    renderNotesSummary()
    renderNotesList()
    renderEditor()
    renderNoteActions()
  }
}

async function openNote(path: string, options: { updateStatus?: boolean; allowDiscardDirty?: boolean } = {}): Promise<void> {
  if (options.allowDiscardDirty !== true && !confirmDiscardUnsavedChanges('打开其他笔记')) {
    return
  }

  state.selectedNotePath = path
  state.noteLoading = true
  state.noteError = null
  state.saveMessage = null
  renderNotesList()
  renderEditor()

  try {
    const document = await invoke<NoteDocument>('notes.read', { path })
    state.currentDocument = document
    state.editorDraft = document.body
    state.editorDirty = false
    state.noteError = null
    state.renamePathInput = document.path
    state.saveMessage = `已加载 · ${formatTimestamp(document.updatedAt)}`
    if (options.updateStatus !== false) {
      setShellStatus(`已打开 ${document.title}`)
    }
    append(`notes.read => ${document.path}`)
  } catch (error) {
    state.currentDocument = null
    state.editorDraft = ''
    state.editorDirty = false
    state.renamePathInput = ''
    state.noteError = extractErrorMessage(error)
    state.saveMessage = null
    if (options.updateStatus !== false) {
      setShellStatus('笔记打开失败', true)
    }
    append(`notes.read.error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  } finally {
    state.noteLoading = false
    renderEditor()
    renderNotesList()
    renderNoteActions()
  }
}

async function saveCurrentNote(): Promise<void> {
  const currentDocument = state.currentDocument
  if (!currentDocument) {
    return
  }

  if (!state.editorDirty && !state.savePending) {
    state.saveMessage = '没有需要保存的修改'
    renderEditor()
    return
  }

  state.savePending = true
  state.noteError = null
  state.saveMessage = '正在保存…'
  setShellStatus('正在保存笔记…')
  renderEditor()

  try {
    const result = await invoke<SaveResult>('notes.save', {
      path: currentDocument.path,
      body: state.editorDraft,
    })

    state.currentDocument = {
      ...currentDocument,
      body: state.editorDraft,
      updatedAt: result.updatedAt,
    }
    state.editorDirty = false
    state.saveMessage = `已保存 · ${formatTimestamp(result.updatedAt)}`
    setShellStatus('笔记已保存')
    append(`notes.save => ${currentDocument.path}`)

    await refreshNotes({
      preserveSelection: true,
      openSelected: false,
      updateStatus: false,
    })
  } catch (error) {
    state.noteError = extractErrorMessage(error)
    state.saveMessage = '保存失败'
    setShellStatus('笔记保存失败', true)
    append(`notes.save.error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  } finally {
    state.savePending = false
    renderEditor()
    renderNotesList()
  }
}

async function createNote(): Promise<void> {
  if (!state.currentWorkspace) {
    state.noteActionMessage = '请先连接一个工作区。'
    state.noteActionIsError = true
    renderNoteActions()
    return
  }

  const title = state.createTitle.trim()
  const path = state.createPath.trim()
  if (title.length === 0 && path.length === 0) {
    state.noteActionMessage = '至少填写标题或目标路径。'
    state.noteActionIsError = true
    renderNoteActions()
    return
  }

  if (!confirmDiscardUnsavedChanges('创建并打开新笔记')) {
    return
  }

  state.createPending = true
  state.noteActionMessage = '正在创建笔记…'
  state.noteActionIsError = false
  renderNoteActions()

  try {
    const payload: { title?: string; path?: string } = {}
    if (title.length > 0) payload.title = title
    if (path.length > 0) payload.path = path

    const document = await invoke<NoteDocument>('notes.create', payload)
    state.createTitle = ''
    state.createPath = ''
    state.selectedNotePath = document.path
    state.noteActionMessage = `已创建 ${document.title}`
    state.noteActionIsError = false
    setShellStatus(`已创建 ${document.title}`)
    append(`notes.create => ${document.path}`)

    await refreshNotes({
      preserveSelection: false,
      openSelected: false,
      updateStatus: false,
      allowDiscardDirty: true,
    })
    await openNote(document.path, { updateStatus: false, allowDiscardDirty: true })
  } catch (error) {
    state.noteActionMessage = extractErrorMessage(error)
    state.noteActionIsError = true
    setShellStatus('创建笔记失败', true)
    append(`notes.create.error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  } finally {
    state.createPending = false
    renderNoteActions()
  }
}

async function renameCurrentNote(): Promise<void> {
  const currentDocument = state.currentDocument
  if (!currentDocument) {
    return
  }

  const nextPath = state.renamePathInput.trim()
  if (nextPath.length === 0) {
    state.noteActionMessage = '请输入新的笔记路径。'
    state.noteActionIsError = true
    renderNoteActions()
    return
  }

  if (nextPath === currentDocument.path) {
    state.noteActionMessage = '新路径与当前路径相同。'
    state.noteActionIsError = true
    renderNoteActions()
    return
  }

  if (!confirmDiscardUnsavedChanges('重命名并重新打开当前笔记')) {
    return
  }

  state.renamePending = true
  state.noteActionMessage = '正在重命名笔记…'
  state.noteActionIsError = false
  renderNoteActions()

  try {
    const result = await invoke<RenameResult>('notes.rename', {
      path: currentDocument.path,
      nextPath,
    })

    state.selectedNotePath = result.path
    state.noteActionMessage = `已重命名为 ${result.path}`
    state.noteActionIsError = false
    setShellStatus('笔记已重命名')
    append(`notes.rename => ${result.previousPath} -> ${result.path}`)

    await refreshNotes({
      preserveSelection: false,
      openSelected: false,
      updateStatus: false,
      allowDiscardDirty: true,
    })
    await openNote(result.path, { updateStatus: false, allowDiscardDirty: true })
  } catch (error) {
    state.noteActionMessage = extractErrorMessage(error)
    state.noteActionIsError = true
    setShellStatus('重命名失败', true)
    append(`notes.rename.error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  } finally {
    state.renamePending = false
    renderNoteActions()
  }
}

async function deleteCurrentNote(): Promise<void> {
  const currentDocument = state.currentDocument
  if (!currentDocument) {
    return
  }

  const confirmed = window.confirm([
    `确认删除笔记「${currentDocument.title}」吗？`,
    currentDocument.path,
    state.editorDirty ? '当前还有未保存修改，删除后这些内容也会一起丢失。' : '',
  ].filter((line) => line.length > 0).join('\n'))
  if (!confirmed) {
    return
  }

  state.deletePending = true
  state.noteActionMessage = '正在删除笔记…'
  state.noteActionIsError = false
  renderNoteActions()

  try {
    const result = await invoke<DeleteResult>('notes.delete', { path: currentDocument.path })
    state.selectedNotePath = null
    state.currentDocument = null
    state.editorDraft = ''
    state.editorDirty = false
    state.renamePathInput = ''
    state.noteActionMessage = `已删除 ${result.path}`
    state.noteActionIsError = false
    setShellStatus('笔记已删除')
    append(`notes.delete => ${result.path}`)

    await refreshNotes({
      preserveSelection: false,
      openSelected: true,
      updateStatus: false,
      allowDiscardDirty: true,
    })
  } catch (error) {
    state.noteActionMessage = extractErrorMessage(error)
    state.noteActionIsError = true
    setShellStatus('删除失败', true)
    append(`notes.delete.error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  } finally {
    state.deletePending = false
    renderNoteActions()
    renderEditor()
  }
}

async function runSearch(): Promise<void> {
  if (!state.currentWorkspace) {
    state.searchError = '请先选择工作区。'
    state.searchStatus = null
    renderSearchView()
    return
  }

  const query = state.searchQuery.trim()
  if (query.length === 0) {
    state.searchError = '请输入搜索关键词。'
    state.searchStatus = null
    renderSearchView()
    return
  }

  state.searchLoading = true
  state.searchError = null
  state.searchStatus = '正在搜索当前工作区…'
  renderSearchView()
  switchView('search')

  try {
    const results = await invoke<NoteSummary[]>('search.query', { query })
    state.searchResults = results
    state.searchStatus = results.length > 0
      ? `找到 ${results.length} 条结果`
      : '没有匹配结果'
    setShellStatus(`搜索完成：${results.length} 条结果`)
    append(`search.query => ${query} (${results.length})`)
  } catch (error) {
    state.searchResults = []
    state.searchError = extractErrorMessage(error)
    state.searchStatus = null
    setShellStatus('搜索失败', true)
    append(`search.query.error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  } finally {
    state.searchLoading = false
    renderSearchView()
  }
}

async function rebuildSearchIndex(): Promise<void> {
  if (!state.currentWorkspace) {
    state.searchError = '请先选择工作区。'
    renderSearchView()
    return
  }

  state.searchRebuilding = true
  state.searchError = null
  state.searchStatus = '正在重建搜索索引…'
  renderSearchView()

  try {
    const result = await invoke<SearchRebuildResult>('search.rebuild')
    state.searchStatus = `索引已刷新 · ${result.count} 篇笔记 · ${result.strategy}`
    setShellStatus('搜索索引已刷新')
    append(`search.rebuild => ${JSON.stringify(result)}`)
    if (state.searchQuery.trim().length > 0) {
      await runSearch()
    }
  } catch (error) {
    state.searchError = extractErrorMessage(error)
    state.searchStatus = null
    setShellStatus('搜索索引刷新失败', true)
    append(`search.rebuild.error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  } finally {
    state.searchRebuilding = false
    renderSearchView()
  }
}

async function saveSettings(): Promise<void> {
  state.settingsSaving = true
  state.settingsStatus = '正在保存设置…'
  state.settingsIsError = false
  renderSettingsView()

  try {
    const snapshot = await invoke<SettingsSnapshot>('settings.set', {
      theme: state.settingsThemeDraft,
      recentWorkspaces: state.recentWorkspaces,
    })
    applySettingsSnapshot(snapshot)
    state.settingsStatus = '设置已保存'
    state.settingsIsError = false
    setShellStatus('设置已保存')
    append(`settings.set => ${JSON.stringify(snapshot)}`)
  } catch (error) {
    state.settingsStatus = extractErrorMessage(error)
    state.settingsIsError = true
    setShellStatus('设置保存失败', true)
    append(`settings.set.error => ${JSON.stringify(normalizeErrorPayload(error), null, 2)}`)
  } finally {
    state.settingsSaving = false
    renderSettingsView()
    renderSettingsSummary()
  }
}

async function clearRecentWorkspaces(): Promise<void> {
  state.recentWorkspaces = []
  renderRecentWorkspaces()
  renderSettingsView()
  await saveSettings()
}

function applySettingsSnapshot(snapshot: SettingsSnapshot): void {
  state.theme = snapshot.theme
  state.settingsThemeDraft = snapshot.theme ?? 'system'
  state.recentWorkspaces = snapshot.recentWorkspaces
  applyTheme(state.settingsThemeDraft)
  renderSettingsSummary()
  renderRecentWorkspaces()
  renderSettingsView()
}

function applyTheme(theme: ThemeName): void {
  const effectiveTheme = theme === 'system'
    ? (window.matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark')
    : theme

  document.documentElement.dataset.theme = effectiveTheme
}

function resolveSelectedPath(notes: NoteSummary[], preserveSelection: boolean): string | null {
  if (notes.length === 0) {
    return null
  }

  if (preserveSelection && state.selectedNotePath) {
    const existing = notes.find((note) => note.path === state.selectedNotePath)
    if (existing) {
      return existing.path
    }
  }

  return notes[0]?.path ?? null
}

function clearNoteState(message: string): void {
  state.notes = []
  state.selectedNotePath = null
  state.currentDocument = null
  state.editorDraft = ''
  state.editorDirty = false
  state.renamePathInput = ''
  state.noteError = message
  state.saveMessage = null
}

function clearCurrentDocumentState(message: string): void {
  state.selectedNotePath = null
  state.currentDocument = null
  state.editorDraft = ''
  state.editorDirty = false
  state.renamePathInput = ''
  state.noteError = message
  state.saveMessage = null
}

function clearEditorForEmptyWorkspace(): void {
  state.selectedNotePath = null
  state.currentDocument = null
  state.editorDraft = ''
  state.editorDirty = false
  state.renamePathInput = ''
  state.noteError = '当前工作区还没有 Markdown 笔记。'
  state.saveMessage = null
}

function renderAll(): void {
  renderNavigation()
  renderWorkspaceControls()
  renderSettingsSummary()
  renderRecentWorkspaces()
  renderNoteActions()
  renderNotesSummary()
  renderNotesList()
  renderEditor()
  renderSearchView()
  renderSettingsView()
}

function renderNavigation(): void {
  shell.workspaceNavButton.classList.toggle('nav-item--active', state.activeView === 'workspace')
  shell.searchNavButton.classList.toggle('nav-item--active', state.activeView === 'search')
  shell.settingsNavButton.classList.toggle('nav-item--active', state.activeView === 'settings')
  shell.workspaceView.hidden = state.activeView !== 'workspace'
  shell.searchView.hidden = state.activeView !== 'search'
  shell.settingsView.hidden = state.activeView !== 'settings'
}

function renderWorkspaceControls(): void {
  shell.workspaceInput.value = state.workspaceInput
  shell.workspaceConnectButton.disabled = state.workspaceLoading || state.workspaceInput.trim().length === 0
  shell.notesRefreshButton.disabled = state.workspaceLoading || state.currentWorkspace == null || state.notesLoading

  if (state.currentWorkspace) {
    shell.workspaceCurrent.innerHTML = `
      <div class="workspace-current-label">当前工作区</div>
      <div class="workspace-current-path">${escapeHtml(state.currentWorkspace)}</div>
    `
    return
  }

  shell.workspaceCurrent.innerHTML = `
    <div class="workspace-current-label">当前工作区</div>
    <div class="workspace-current-empty">尚未选择工作区。请输入一个本地目录路径。</div>
  `
}

function renderSettingsSummary(): void {
  const themeLabel = state.theme ?? 'system'
  shell.settingsSummary.innerHTML = `
    <div class="settings-summary-value">Theme · ${escapeHtml(themeLabel)}</div>
    <div class="settings-summary-copy">最近工作区 ${state.recentWorkspaces.length} 个</div>
  `
}

function renderRecentWorkspaces(): void {
  if (state.recentWorkspaces.length === 0) {
    shell.recentWorkspaces.innerHTML = '<div class="empty-inline">还没有最近工作区记录。</div>'
    return
  }

  shell.recentWorkspaces.innerHTML = state.recentWorkspaces
    .map((path) => {
      const active = path === state.currentWorkspace
      return `
        <button
          class="recent-chip${active ? ' recent-chip--active' : ''}"
          type="button"
          data-workspace-path="${escapeHtml(path)}"
        >
          ${escapeHtml(path)}
        </button>
      `
    })
    .join('')
}

function renderNoteActions(): void {
  shell.createTitleInput.value = state.createTitle
  shell.createPathInput.value = state.createPath
  if (shell.renamePathInput.value !== state.renamePathInput) {
    shell.renamePathInput.value = state.renamePathInput
  }

  const canCreate = state.currentWorkspace != null && !state.createPending && (state.createTitle.trim().length > 0 || state.createPath.trim().length > 0)
  const currentDocument = state.currentDocument
  const canRename = currentDocument != null && !state.renamePending && state.renamePathInput.trim().length > 0 && state.renamePathInput.trim() !== currentDocument.path
  const canDelete = currentDocument != null && !state.deletePending

  shell.createButton.disabled = !canCreate
  shell.renameButton.disabled = !canRename
  shell.deleteButton.disabled = !canDelete
  shell.renamePathInput.disabled = currentDocument == null || state.renamePending || state.deletePending

  const defaultMessage = currentDocument
    ? '可直接重命名或删除当前选中笔记。'
    : '新建笔记后会自动打开；选中笔记后可重命名或删除。'

  shell.noteActionsStatus.textContent = state.noteActionMessage ?? defaultMessage
  shell.noteActionsStatus.classList.toggle('inline-status--error', state.noteActionIsError)
}

function renderNotesSummary(): void {
  if (!state.currentWorkspace) {
    shell.notesSummary.hidden = true
    return
  }

  shell.notesSummary.hidden = false
  shell.notesSummary.classList.toggle('inline-status--error', state.notesError !== null)

  if (state.notesLoading) {
    shell.notesSummary.textContent = '正在刷新笔记列表…'
    return
  }

  if (state.notesError) {
    shell.notesSummary.textContent = '笔记列表刷新失败，请稍后重试。'
    return
  }

  if (state.notesLastLoadedAt == null) {
    shell.notesSummary.textContent = '连接工作区后即可查看目录分组与刷新摘要。'
    return
  }

  shell.notesSummary.textContent = formatNotesRefreshSummary(state.notes, state.notesLastLoadedAt)
}

function renderNotesList(): void {
  if (!state.currentWorkspace) {
    shell.notesList.innerHTML = '<div class="empty-state">先连接一个工作区，再加载笔记列表。</div>'
    return
  }

  if (state.notesLoading) {
    shell.notesList.innerHTML = '<div class="empty-state">正在扫描工作区中的 Markdown 笔记…</div>'
    return
  }

  if (state.notesError) {
    shell.notesList.innerHTML = `<div class="empty-state empty-state--error">${escapeHtml(state.notesError)}</div>`
    return
  }

  if (state.notes.length === 0) {
    shell.notesList.innerHTML = '<div class="empty-state">这个工作区里还没有 Markdown 笔记。</div>'
    return
  }

  shell.notesList.innerHTML = groupNotesByDirectory(state.notes)
    .map((group) => {
      return `
        <section class="note-tree-group">
          <div class="note-tree-group-header">
            <span class="note-tree-group-label">${escapeHtml(group.label)}</span>
            <span class="note-tree-group-count">${group.notes.length} 篇</span>
          </div>
          <div class="note-tree-group-list">
            ${group.notes.map((note) => renderGroupedNoteCard(note)).join('')}
          </div>
        </section>
      `
    })
    .join('')
}

function renderEditor(): void {
  const hasDocument = state.currentDocument !== null

  shell.editorEmpty.hidden = hasDocument || state.noteLoading
  shell.editorTextarea.disabled = !hasDocument || state.noteLoading || state.savePending
  shell.saveButton.disabled = !hasDocument || state.noteLoading || state.savePending || !state.editorDirty

  if (state.currentDocument == null) {
    shell.editorTitle.textContent = '尚未选择笔记'
    shell.editorPath.textContent = '从左侧列表中打开一篇笔记后即可编辑。'
    shell.editorMeta.textContent = state.noteLoading
      ? '正在加载笔记内容…'
      : (state.noteError ?? '支持直接修改正文并调用 notes.save。')
    if (shell.editorTextarea.value !== '') {
      shell.editorTextarea.value = ''
    }
    shell.saveStatus.textContent = state.savePending ? '正在保存…' : (state.saveMessage ?? '未选中笔记')
    shell.saveStatus.classList.toggle('editor-save-status--error', state.noteError !== null)
    return
  }

  const currentDocument: NoteDocument = state.currentDocument

  shell.editorTitle.textContent = currentDocument.title
  shell.editorPath.textContent = currentDocument.path
  shell.editorMeta.textContent = state.noteLoading
    ? '正在重新加载笔记…'
    : `最近更新时间 ${formatTimestamp(currentDocument.updatedAt)}`

  if (shell.editorTextarea.value !== state.editorDraft) {
    shell.editorTextarea.value = state.editorDraft
  }

  const status = state.noteError ?? state.saveMessage ?? (state.editorDirty ? '有未保存修改' : '内容已同步')
  shell.saveStatus.textContent = status
  shell.saveStatus.classList.toggle('editor-save-status--error', state.noteError !== null)
}

function renderSearchView(): void {
  shell.searchInput.value = state.searchQuery
  shell.searchButton.disabled = state.searchLoading || state.searchQuery.trim().length === 0 || state.currentWorkspace == null
  shell.searchRebuildButton.disabled = state.searchRebuilding || state.currentWorkspace == null
  shell.searchStatus.textContent = state.searchError ?? state.searchStatus ?? '输入关键词后即可在当前工作区搜索。'
  shell.searchStatus.classList.toggle('inline-status--error', state.searchError !== null)

  if (!state.currentWorkspace) {
    shell.searchResults.innerHTML = '<div class="empty-state">先连接一个工作区，再执行搜索。</div>'
    return
  }

  if (state.searchLoading) {
    shell.searchResults.innerHTML = '<div class="empty-state">正在扫描与匹配 Markdown 笔记…</div>'
    return
  }

  if (state.searchResults.length === 0) {
    shell.searchResults.innerHTML = '<div class="empty-state">搜索结果会显示在这里；点击结果可直接打开对应笔记。</div>'
    return
  }

  shell.searchResults.innerHTML = state.searchResults
    .map((note) => {
      const excerpt = note.excerpt.trim().length > 0 ? note.excerpt : '暂无摘要'
      return `
        <button class="search-card" type="button" data-search-path="${escapeHtml(note.path)}">
          <div class="note-card-title">${escapeHtml(note.title)}</div>
          <div class="note-card-meta">${escapeHtml(note.path)} · ${escapeHtml(formatTimestamp(note.updatedAt))}</div>
          <div class="note-card-excerpt">${escapeHtml(excerpt)}</div>
        </button>
      `
    })
    .join('')
}

function renderSettingsView(): void {
  shell.themeSelect.value = state.settingsThemeDraft
  shell.saveSettingsButton.disabled = state.settingsSaving
  shell.clearRecentsButton.disabled = state.settingsSaving || state.recentWorkspaces.length === 0
  shell.settingsStatus.textContent = state.settingsStatus ?? '当前可保存主题，并管理最近工作区记录。'
  shell.settingsStatus.classList.toggle('inline-status--error', state.settingsIsError)

  if (state.recentWorkspaces.length === 0) {
    shell.settingsRecentList.innerHTML = '<div class="empty-inline">暂无最近工作区记录。</div>'
    return
  }

  shell.settingsRecentList.innerHTML = state.recentWorkspaces
    .map((path) => `<div class="recent-list-item">${escapeHtml(path)}</div>`)
    .join('')
}

function renderRuntimeState(): void {
  shell.runtimeState.textContent = [
    `bootstrapReady=${bridgeWindow.__ZIGDESK_BOOTSTRAP_READY__ === true}`,
    `windowLabel=${bridgeWindow.__ZIGDESK_CURRENT_WINDOW_LABEL__ ?? 'unknown'}`,
    `source=${bridgeWindow.__ZIGDESK_SOURCE__ ?? 'unknown'}`,
  ].join(' | ')
}

function hasUnsavedDraft(): boolean {
  return state.currentDocument !== null && state.editorDirty && !state.savePending
}

function confirmDiscardUnsavedChanges(actionLabel: string): boolean {
  if (!hasUnsavedDraft()) {
    return true
  }

  const confirmed = window.confirm(`当前笔记有未保存修改。\n继续${actionLabel}会丢失这些内容。\n\n是否继续？`)
  if (!confirmed) {
    setShellStatus('已取消操作，当前草稿已保留')
    return false
  }

  if (state.currentDocument) {
    state.editorDraft = state.currentDocument.body
    state.saveMessage = `已放弃未保存修改 · ${formatTimestamp(state.currentDocument.updatedAt)}`
  } else {
    state.editorDraft = ''
    state.saveMessage = null
  }
  state.editorDirty = false
  state.noteError = null
  renderEditor()
  renderNotesList()
  renderNoteActions()
  return true
}

window.addEventListener('beforeunload', (event) => {
  if (!hasUnsavedDraft()) {
    return
  }

  event.preventDefault()
  event.returnValue = ''
})

function renderInitialOutput(): void {
  append('single-window shell mounted')
  append('D2-D6 + Search UI binding enabled: workspace, note CRUD, editor, settings, search')
  append(`diag-count=${bridgeDiagnostics.length}`)
}

function setShellStatus(message: string, isError = false): void {
  shell.statusPill.textContent = message
  shell.statusPill.classList.toggle('status-pill--error', isError)
}

function append(message: string): void {
  shell.output.textContent += `${message}\n`
}

function appendAuthorityDiagnostics(error: unknown): void {
  const normalized = normalizeErrorPayload(error)
  append(`authority-error => ${JSON.stringify(normalized, null, 2)}`)

  const detailsSource = normalized.details_json ?? normalized.detailsJson
  const parsed = typeof detailsSource === 'string' ? safeParseJson(detailsSource) : undefined
  if (parsed) {
    append(`authority-details => ${JSON.stringify(parsed, null, 2)}`)
  }
}

function extractErrorMessage(error: unknown): string {
  const normalized = normalizeErrorPayload(error)
  return normalized.code ? `${normalized.message} (${normalized.code})` : normalized.message
}

function normalizeErrorPayload(error: unknown): {
  message: string
  code?: string
  details_json?: string
  detailsJson?: string
} {
  if (error instanceof Error) {
    const extended = error as Error & {
      code?: unknown
      details_json?: unknown
      detailsJson?: unknown
    }

    return {
      message: error.message,
      code: typeof extended.code === 'string' ? extended.code : undefined,
      details_json: typeof extended.details_json === 'string' ? extended.details_json : undefined,
      detailsJson: typeof extended.detailsJson === 'string' ? extended.detailsJson : undefined,
    }
  }

  if (isZigdeskError(error)) {
    return {
      message: error.message,
      code: error.code,
      details_json: error.details_json,
    }
  }

  return {
    message: String(error),
  }
}

function isZigdeskError(error: unknown): error is ZigdeskError {
  return typeof error === 'object' && error !== null && 'message' in error && 'code' in error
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

function parseTheme(value: string): ThemeName {
  if (value === 'light' || value === 'dark' || value === 'system') {
    return value
  }
  return 'system'
}

function formatTimestamp(value: number): string {
  if (!Number.isFinite(value)) {
    return '未知时间'
  }

  return timeFormatter.format(new Date(value))
}

function renderGroupedNoteCard(note: NoteSummary): string {
  const active = note.path === state.selectedNotePath
  const excerpt = note.excerpt.trim().length > 0 ? note.excerpt : '暂无摘要'

  return `
    <button
      class="note-card note-card--tree${active ? ' note-card--active' : ''}"
      type="button"
      data-note-path="${escapeHtml(note.path)}"
    >
      <div class="note-card-title">${escapeHtml(note.title)}</div>
      <div class="note-card-meta note-card-meta--tree">${escapeHtml(getNoteLeafPath(note.path))} · ${escapeHtml(formatTimestamp(note.updatedAt))}</div>
      <div class="note-card-excerpt">${escapeHtml(excerpt)}</div>
    </button>
  `
}

function groupNotesByDirectory(notes: NoteSummary[]): NoteDirectoryGroup[] {
  const grouped = new Map<string, NoteSummary[]>()

  for (const note of notes) {
    const directoryPath = getNoteDirectoryPath(note.path)
    const existing = grouped.get(directoryPath)
    if (existing) {
      existing.push(note)
      continue
    }

    grouped.set(directoryPath, [note])
  }

  return Array.from(grouped.entries())
    .sort(([leftPath], [rightPath]) => compareDirectoryPaths(leftPath, rightPath))
    .map(([directoryPath, groupedNotes]) => ({
      directoryPath,
      label: directoryPath.length > 0 ? directoryPath : 'Workspace root',
      notes: [...groupedNotes].sort((leftNote, rightNote) => leftNote.path.localeCompare(rightNote.path, 'zh-CN')),
    }))
}

function compareDirectoryPaths(leftPath: string, rightPath: string): number {
  if (leftPath.length === 0) {
    return rightPath.length === 0 ? 0 : -1
  }

  if (rightPath.length === 0) {
    return 1
  }

  return leftPath.localeCompare(rightPath, 'zh-CN')
}

function getNoteDirectoryPath(path: string): string {
  const normalizedPath = path.split('\\').join('/')
  const separatorIndex = normalizedPath.lastIndexOf('/')
  if (separatorIndex < 0) {
    return ''
  }

  return normalizedPath.slice(0, separatorIndex)
}

function getNoteLeafPath(path: string): string {
  const normalizedPath = path.split('\\').join('/')
  const separatorIndex = normalizedPath.lastIndexOf('/')
  if (separatorIndex < 0) {
    return normalizedPath
  }

  return normalizedPath.slice(separatorIndex + 1)
}

function formatNotesRefreshSummary(notes: NoteSummary[], lastLoadedAt: number): string {
  const groups = groupNotesByDirectory(notes)
  const directoryCount = groups.filter((group) => group.directoryPath.length > 0).length
  const summaryParts = [`已刷新 · ${notes.length} 篇笔记`]

  if (directoryCount > 0) {
    summaryParts.push(`${directoryCount} 个目录`)
  }

  summaryParts.push(formatTimestamp(lastLoadedAt))
  return summaryParts.join(' · ')
}

function escapeHtml(value: string): string {
  return value
    .split('&').join('&amp;')
    .split('<').join('&lt;')
    .split('>').join('&gt;')
    .split('"').join('&quot;')
    .split("'").join('&#39;')
}

function mustElement(id: string): HTMLElement {
  const element = document.getElementById(id)
  if (!(element instanceof HTMLElement)) {
    throw new Error(`missing #${id}`)
  }
  return element
}

function mustButton(id: string): HTMLButtonElement {
  const element = document.getElementById(id)
  if (!(element instanceof HTMLButtonElement)) {
    throw new Error(`missing button #${id}`)
  }
  return element
}

function mustInput(id: string): HTMLInputElement {
  const element = document.getElementById(id)
  if (!(element instanceof HTMLInputElement)) {
    throw new Error(`missing input #${id}`)
  }
  return element
}

function mustTextArea(id: string): HTMLTextAreaElement {
  const element = document.getElementById(id)
  if (!(element instanceof HTMLTextAreaElement)) {
    throw new Error(`missing textarea #${id}`)
  }
  return element
}

function mustSelect(id: string): HTMLSelectElement {
  const element = document.getElementById(id)
  if (!(element instanceof HTMLSelectElement)) {
    throw new Error(`missing select #${id}`)
  }
  return element
}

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
          <button id="nav-workspace" class="nav-item nav-item--active" type="button">Workspace</button>
          <button id="nav-search" class="nav-item" type="button">Search</button>
          <button id="nav-settings" class="nav-item" type="button">Settings</button>
        </nav>

        <div class="settings-entry">
          <div>
            <div class="settings-title">Settings</div>
            <div id="settings-summary" class="settings-copy"></div>
          </div>
          <button id="reload-state-btn" class="ghost-button" type="button">Reload</button>
        </div>
      </aside>

      <main class="workspace-root">
        <header class="topbar">
          <div>
            <div class="topbar-kicker">Single-window app shell</div>
            <div class="topbar-title">Workspace, note lifecycle, editor, settings, and search are wired to host commands</div>
          </div>
          <div class="topbar-actions">
            <span id="shell-status" class="status-pill">Waiting for host</span>
            <button id="meta-btn" class="primary-button" type="button">Invoke Metadata</button>
            <button id="authority-btn" class="ghost-button" type="button">Test Authority Deny</button>
          </div>
        </header>

        <section id="workspace-view" class="view-section">
          <section class="workspace-grid">
            <section class="panel panel--list">
              <div class="panel-header">
                <div>
                  <div class="panel-kicker">Workspace + Notes</div>
                  <h2>当前工作区</h2>
                </div>
                <button id="notes-refresh-btn" class="ghost-button" type="button">Refresh</button>
              </div>

              <div class="workspace-card">
                <label class="field-label" for="workspace-input">Workspace path</label>
                <div class="workspace-input-row">
                  <input id="workspace-input" class="workspace-input" type="text" placeholder="输入本地工作区路径" />
                  <button id="workspace-connect-btn" class="primary-button" type="button">Connect</button>
                </div>
                <div id="workspace-current" class="workspace-current"></div>
                <div>
                  <div class="subsection-title">Recent workspaces</div>
                  <div id="recent-workspaces" class="recent-workspaces"></div>
                </div>
              </div>

              <div class="note-actions-grid">
                <section class="note-action-card">
                  <div class="subsection-title">Create note</div>
                  <input id="create-title-input" class="workspace-input workspace-input--compact" type="text" placeholder="标题（可选，和路径二选一即可）" />
                  <input id="create-path-input" class="workspace-input workspace-input--compact" type="text" placeholder="路径（可选，如 notes/today.md）" />
                  <button id="create-note-btn" class="primary-button" type="button">Create</button>
                </section>

                <section class="note-action-card">
                  <div class="subsection-title">Selected note actions</div>
                  <input id="rename-path-input" class="workspace-input workspace-input--compact" type="text" placeholder="新的相对路径，如 archive/today.md" />
                  <div class="action-row">
                    <button id="rename-note-btn" class="ghost-button" type="button">Rename</button>
                    <button id="delete-note-btn" class="danger-button" type="button">Delete</button>
                  </div>
                </section>
              </div>

              <div id="note-actions-status" class="inline-status"></div>
              <div id="notes-summary" class="inline-status notes-summary" hidden></div>
              <div id="notes-list" class="note-list"></div>
            </section>

            <section class="panel panel--editor">
              <div class="panel-header">
                <div>
                  <div class="panel-kicker">Editor</div>
                  <h2>选中的笔记</h2>
                </div>
                <div class="editor-header-actions">
                  <span id="editor-save-status" class="editor-save-status">未选中笔记</span>
                  <button id="save-btn" class="primary-button" type="button">Save</button>
                </div>
              </div>

              <div class="editor-surface">
                <div id="editor-empty" class="empty-state">从左侧列表中打开一篇笔记后即可编辑。</div>
                <div class="editor-stack">
                  <div class="editor-header-block">
                    <div id="editor-title" class="editor-title">尚未选择笔记</div>
                    <div id="editor-note-path" class="editor-note-path">从左侧列表中打开一篇笔记后即可编辑。</div>
                    <div id="editor-note-meta" class="editor-note-meta">支持直接修改正文并调用 notes.save。</div>
                  </div>
                  <textarea id="editor-textarea" class="editor-textarea" spellcheck="false"></textarea>
                </div>
              </div>
            </section>
          </section>
        </section>

        <section id="search-view" class="view-section" hidden>
          <section class="panel panel--full">
            <div class="panel-header">
              <div>
                <div class="panel-kicker">Search</div>
                <h2>搜索当前工作区</h2>
              </div>
              <div class="helper-copy">基于 path / title / 简单内容匹配</div>
            </div>
            <div class="search-toolbar">
              <input id="search-input" class="workspace-input" type="text" placeholder="输入标题、路径或正文片段" />
              <button id="search-btn" class="primary-button" type="button">Search</button>
              <button id="search-rebuild-btn" class="ghost-button" type="button">Rebuild Index</button>
            </div>
            <div id="search-status" class="inline-status"></div>
            <div id="search-results" class="search-results"></div>
          </section>
        </section>

        <section id="settings-view" class="view-section" hidden>
          <section class="panel panel--full">
            <div class="panel-header">
              <div>
                <div class="panel-kicker">Settings</div>
                <h2>应用设置</h2>
              </div>
              <div class="helper-copy">当前保存到产品本地 store 中</div>
            </div>

            <div class="settings-grid">
              <section class="settings-card">
                <div class="subsection-title">Theme</div>
                <select id="theme-select" class="theme-select">
                  <option value="system">System</option>
                  <option value="dark">Dark</option>
                  <option value="light">Light</option>
                </select>
                <button id="save-settings-btn" class="primary-button" type="button">Save Settings</button>
                <div id="settings-status" class="inline-status"></div>
              </section>

              <section class="settings-card">
                <div class="subsection-title">Recent workspaces</div>
                <div id="settings-recent-list" class="recent-list"></div>
                <button id="clear-recents-btn" class="ghost-button" type="button">Clear History</button>
              </section>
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
      --danger-strong: #ef4444;
      --shadow: 0 24px 80px rgba(2, 8, 23, 0.45);
    }

    :root[data-theme='light'] {
      color-scheme: light;
      --bg: #f4f7fb;
      --panel: rgba(255, 255, 255, 0.92);
      --panel-strong: #ffffff;
      --panel-soft: rgba(241, 245, 249, 0.95);
      --border: rgba(15, 23, 42, 0.12);
      --text: #0f172a;
      --muted: #475569;
      --accent: #0284c7;
      --accent-strong: #0ea5e9;
      --danger: #e11d48;
      --danger-strong: #be123c;
      --shadow: 0 20px 60px rgba(15, 23, 42, 0.12);
    }

    * {
      box-sizing: border-box;
    }

    [hidden] {
      display: none !important;
    }

    body {
      margin: 0;
      min-height: 100vh;
      font-family: Inter, Arial, sans-serif;
      background:
        radial-gradient(circle at top left, rgba(14, 165, 233, 0.18), transparent 30%),
        radial-gradient(circle at bottom right, rgba(59, 130, 246, 0.16), transparent 26%),
        linear-gradient(135deg, #020617 0%, var(--bg) 48%, #0f172a 100%);
      color: var(--text);
    }

    button,
    input,
    textarea,
    select {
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

    :root[data-theme='light'] .shell-sidebar {
      background: linear-gradient(180deg, rgba(255, 255, 255, 0.98), rgba(241, 245, 249, 0.92));
    }

    .brand-block h1,
    .panel-header h2 {
      margin: 0;
      font-size: 1.25rem;
    }

    .brand-kicker,
    .topbar-kicker,
    .panel-kicker,
    .subsection-title,
    .field-label,
    .workspace-current-label {
      font-size: 0.72rem;
      letter-spacing: 0.14em;
      text-transform: uppercase;
      color: var(--accent);
    }

    .brand-kicker,
    .topbar-kicker,
    .panel-kicker,
    .field-label,
    .workspace-current-label {
      margin-bottom: 10px;
    }

    .subsection-title {
      margin-bottom: 12px;
    }

    .brand-copy,
    .settings-copy,
    .note-card-meta,
    .note-tree-group-count,
    .runtime-state,
    .workspace-current-empty,
    .editor-note-path,
    .editor-note-meta,
    .note-card-excerpt,
    .settings-summary-copy,
    .helper-copy {
      color: var(--muted);
      line-height: 1.5;
    }

    .sidebar-nav,
    .view-section,
    .note-list,
    .recent-workspaces,
    .search-results,
    .recent-list,
    .note-tree-group,
    .note-tree-group-list {
      display: grid;
      gap: 12px;
    }

    .nav-item,
    .ghost-button,
    .primary-button,
    .danger-button,
    .recent-chip,
    .note-card,
    .search-card {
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

    .nav-item:hover:not(:disabled),
    .ghost-button:hover:not(:disabled),
    .primary-button:hover:not(:disabled),
    .danger-button:hover:not(:disabled),
    .note-card:hover:not(:disabled),
    .search-card:hover:not(:disabled),
    .recent-chip:hover:not(:disabled) {
      transform: translateY(-1px);
    }

    .settings-entry,
    .panel,
    .note-card,
    .search-card,
    .editor-surface,
    .workspace-card,
    .workspace-input,
    .editor-textarea,
    .recent-chip,
    .note-action-card,
    .settings-card,
    .theme-select {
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
    .topbar-title,
    .workspace-current-path,
    .settings-summary-value {
      font-weight: 600;
    }

    .ghost-button,
    .primary-button,
    .danger-button,
    .recent-chip {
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

    .danger-button {
      background: linear-gradient(135deg, var(--danger), var(--danger-strong));
      color: white;
      border-color: transparent;
      font-weight: 700;
    }

    .ghost-button:disabled,
    .primary-button:disabled,
    .danger-button:disabled,
    .recent-chip:disabled,
    .note-card:disabled,
    .search-card:disabled,
    .workspace-input:disabled,
    .editor-textarea:disabled,
    .theme-select:disabled {
      opacity: 0.45;
      cursor: not-allowed;
      transform: none;
    }

    .recent-chip {
      text-align: left;
      font-size: 0.92rem;
    }

    .recent-chip--active {
      border-color: rgba(56, 189, 248, 0.4);
      background: linear-gradient(135deg, rgba(56, 189, 248, 0.18), rgba(15, 23, 42, 0.86));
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

    .topbar-actions,
    .editor-header-actions,
    .action-row,
    .search-toolbar {
      display: flex;
      align-items: center;
      gap: 12px;
      flex-wrap: wrap;
    }

    .status-pill,
    .editor-save-status,
    .inline-status {
      padding: 9px 12px;
      border-radius: 999px;
      background: rgba(56, 189, 248, 0.14);
      border: 1px solid rgba(56, 189, 248, 0.22);
      color: #bae6fd;
      font-size: 0.9rem;
    }

    .status-pill--error,
    .editor-save-status--error,
    .inline-status--error {
      color: #fecdd3;
      background: rgba(251, 113, 133, 0.14);
      border-color: rgba(251, 113, 133, 0.24);
    }

    :root[data-theme='light'] .status-pill,
    :root[data-theme='light'] .editor-save-status,
    :root[data-theme='light'] .inline-status {
      color: #075985;
      background: rgba(14, 165, 233, 0.12);
    }

    :root[data-theme='light'] .status-pill--error,
    :root[data-theme='light'] .editor-save-status--error,
    :root[data-theme='light'] .inline-status--error {
      color: #9f1239;
      background: rgba(244, 63, 94, 0.12);
    }

    .workspace-grid {
      display: grid;
      grid-template-columns: minmax(340px, 420px) 1fr;
      gap: 20px;
      min-height: 620px;
    }

    .panel,
    .panel--full {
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

    .workspace-card,
    .note-action-card,
    .settings-card {
      padding: 18px;
      border-radius: 18px;
      display: grid;
      gap: 16px;
    }

    .note-actions-grid,
    .settings-grid {
      display: grid;
      grid-template-columns: repeat(2, minmax(0, 1fr));
      gap: 16px;
    }

    .workspace-input-row {
      display: grid;
      grid-template-columns: 1fr auto;
      gap: 12px;
    }

    .workspace-input,
    .editor-textarea,
    .theme-select {
      width: 100%;
      border-radius: 16px;
      padding: 14px 16px;
      color: var(--text);
      background: rgba(2, 6, 23, 0.72);
      outline: none;
    }

    .workspace-input--compact {
      padding: 12px 14px;
    }

    :root[data-theme='light'] .workspace-input,
    :root[data-theme='light'] .editor-textarea,
    :root[data-theme='light'] .theme-select {
      background: rgba(255, 255, 255, 0.88);
    }

    .workspace-input:focus,
    .editor-textarea:focus,
    .theme-select:focus {
      border-color: rgba(56, 189, 248, 0.46);
      box-shadow: 0 0 0 3px rgba(56, 189, 248, 0.16);
    }

    .workspace-current {
      padding: 14px 16px;
      border-radius: 16px;
      background: rgba(2, 6, 23, 0.42);
      border: 1px solid rgba(148, 163, 184, 0.12);
      display: grid;
      gap: 8px;
    }

    .note-card,
    .search-card {
      padding: 15px;
      border-radius: 18px;
      text-align: left;
      color: var(--text);
      display: grid;
      gap: 8px;
    }

    .note-card--tree {
      padding: 14px 15px;
      gap: 6px;
    }

    .note-card-meta--tree {
      font-size: 0.86rem;
    }

    .notes-summary {
      justify-self: start;
    }

    .note-tree-group {
      gap: 10px;
    }

    .note-tree-group-header {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
      padding: 0 4px;
      font-size: 0.74rem;
      letter-spacing: 0.12em;
      text-transform: uppercase;
      color: var(--accent);
    }

    .note-tree-group-label {
      overflow-wrap: anywhere;
    }

    .note-tree-group-list {
      margin-left: 8px;
      padding-left: 14px;
      border-left: 1px solid rgba(56, 189, 248, 0.14);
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

    .editor-stack {
      display: grid;
      gap: 16px;
      min-height: 100%;
    }

    .editor-header-block {
      display: grid;
      gap: 8px;
    }

    .editor-note-path {
      word-break: break-all;
    }

    .editor-textarea {
      min-height: 360px;
      resize: vertical;
      line-height: 1.7;
    }

    .empty-state,
    .empty-inline,
    .recent-list-item {
      color: var(--muted);
      padding: 16px;
      border-radius: 16px;
      border: 1px dashed rgba(148, 163, 184, 0.2);
      background: rgba(2, 6, 23, 0.36);
      line-height: 1.6;
    }

    .empty-inline,
    .recent-list-item {
      padding: 12px 14px;
    }

    .empty-state--error {
      color: #fecdd3;
      border-color: rgba(251, 113, 133, 0.28);
      background: rgba(127, 29, 29, 0.18);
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

    @media (max-width: 1280px) {
      .workspace-grid,
      .note-actions-grid,
      .settings-grid {
        grid-template-columns: 1fr;
      }
    }

    @media (max-width: 1200px) {
      .topbar {
        align-items: flex-start;
        flex-direction: column;
      }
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

    @media (max-width: 640px) {
      .workspace-input-row,
      .search-toolbar,
      .action-row {
        grid-template-columns: 1fr;
        display: grid;
      }

      .editor-header-actions,
      .topbar-actions {
        width: 100%;
      }

      .editor-save-status,
      .status-pill,
      .inline-status {
        width: 100%;
      }
    }
  `
  document.head.appendChild(style)
}
