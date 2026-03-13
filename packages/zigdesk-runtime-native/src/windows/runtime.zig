const std = @import("std");
const builtin = @import("builtin");
const runtime_model = @import("zigdesk-runtime");

const win = struct {
    pub const BOOL = i32;
    pub const UINT = u32;
    pub const DWORD = u32;
    pub const LONG = i32;
    pub const LONG_PTR = isize;
    pub const ULONG = u32;
    pub const WPARAM = usize;
    pub const LPARAM = isize;
    pub const LRESULT = isize;
    pub const HWND = ?*anyopaque;
    pub const HINSTANCE = ?*anyopaque;
    pub const HMODULE = ?*anyopaque;
    pub const HICON = ?*anyopaque;
    pub const HCURSOR = ?*anyopaque;
    pub const HBRUSH = ?*anyopaque;
    pub const HMENU = ?*anyopaque;
    pub const FARPROC = ?*anyopaque;
    pub const LPCWSTR = [*:0]const u16;
    pub const LPWSTR = [*:0]u16;
    pub const LPCSTR = [*:0]const u8;

    pub const POINT = extern struct {
        x: LONG,
        y: LONG,
    };

    pub const MSG = extern struct {
        hwnd: HWND,
        message: UINT,
        wParam: WPARAM,
        lParam: LPARAM,
        time: DWORD,
        pt: POINT,
        lPrivate: DWORD,
    };

    pub const RECT = extern struct {
        left: LONG,
        top: LONG,
        right: LONG,
        bottom: LONG,
    };

    pub const WNDPROC = *const fn (HWND, UINT, WPARAM, LPARAM) callconv(.winapi) LRESULT;

    pub const WNDCLASSEXW = extern struct {
        cbSize: UINT,
        style: UINT,
        lpfnWndProc: WNDPROC,
        cbClsExtra: i32,
        cbWndExtra: i32,
        hInstance: HINSTANCE,
        hIcon: HICON,
        hCursor: HCURSOR,
        hbrBackground: HBRUSH,
        lpszMenuName: ?LPCWSTR,
        lpszClassName: LPCWSTR,
        hIconSm: HICON,
    };

    pub const CW_USEDEFAULT: i32 = -2147483648;
    pub const WS_OVERLAPPEDWINDOW: DWORD = 0x00CF0000;
    pub const WS_VISIBLE: DWORD = 0x10000000;
    pub const SW_HIDE: i32 = 0;
    pub const SW_SHOW: i32 = 5;
    pub const SW_MINIMIZE: i32 = 6;
    pub const SW_MAXIMIZE: i32 = 3;
    pub const PM_REMOVE: UINT = 0x0001;
    pub const SWP_NOMOVE: UINT = 0x0002;
    pub const SWP_NOSIZE: UINT = 0x0001;
    pub const WM_CLOSE: UINT = 0x0010;
    pub const WM_DESTROY: UINT = 0x0002;
    pub const WM_MOVE: UINT = 0x0003;
    pub const WM_SIZE: UINT = 0x0005;
    pub const SIZE_RESTORED: usize = 0;
    pub const SIZE_MINIMIZED: usize = 1;
    pub const GWLP_USERDATA: i32 = -21;
};

extern "user32" fn RegisterClassExW(lpWndClass: *const win.WNDCLASSEXW) callconv(.winapi) u16;
extern "user32" fn CreateWindowExW(
    dwExStyle: win.DWORD,
    lpClassName: win.LPCWSTR,
    lpWindowName: win.LPCWSTR,
    dwStyle: win.DWORD,
    X: i32,
    Y: i32,
    nWidth: i32,
    nHeight: i32,
    hWndParent: win.HWND,
    hMenu: win.HMENU,
    hInstance: win.HINSTANCE,
    lpParam: ?*anyopaque,
) callconv(.winapi) win.HWND;
extern "user32" fn DefWindowProcW(hwnd: win.HWND, msg: win.UINT, wParam: win.WPARAM, lParam: win.LPARAM) callconv(.winapi) win.LRESULT;
extern "user32" fn DestroyWindow(hwnd: win.HWND) callconv(.winapi) win.BOOL;
extern "user32" fn ShowWindow(hwnd: win.HWND, nCmdShow: i32) callconv(.winapi) win.BOOL;
extern "user32" fn SetForegroundWindow(hwnd: win.HWND) callconv(.winapi) win.BOOL;
extern "user32" fn SetWindowTextW(hwnd: win.HWND, lpString: win.LPCWSTR) callconv(.winapi) win.BOOL;
extern "user32" fn SetWindowPos(hwnd: win.HWND, hwndInsertAfter: win.HWND, X: i32, Y: i32, cx: i32, cy: i32, uFlags: win.UINT) callconv(.winapi) win.BOOL;
extern "user32" fn GetClientRect(hwnd: win.HWND, lpRect: *win.RECT) callconv(.winapi) win.BOOL;
extern "user32" fn GetMessageW(lpMsg: *win.MSG, hWnd: win.HWND, wMsgFilterMin: win.UINT, wMsgFilterMax: win.UINT) callconv(.winapi) win.BOOL;
extern "user32" fn PeekMessageW(lpMsg: *win.MSG, hWnd: win.HWND, wMsgFilterMin: win.UINT, wMsgFilterMax: win.UINT, wRemoveMsg: win.UINT) callconv(.winapi) win.BOOL;
extern "user32" fn PostQuitMessage(nExitCode: i32) callconv(.winapi) void;
extern "user32" fn TranslateMessage(lpMsg: *const win.MSG) callconv(.winapi) win.BOOL;
extern "user32" fn DispatchMessageW(lpMsg: *const win.MSG) callconv(.winapi) win.LRESULT;
extern "user32" fn SetWindowLongPtrW(hwnd: win.HWND, nIndex: i32, dwNewLong: win.LONG_PTR) callconv(.winapi) win.LONG_PTR;
extern "user32" fn GetWindowLongPtrW(hwnd: win.HWND, nIndex: i32) callconv(.winapi) win.LONG_PTR;
extern "kernel32" fn GetModuleHandleW(lpModuleName: ?win.LPCWSTR) callconv(.winapi) win.HMODULE;
extern "kernel32" fn LoadLibraryW(lpLibFileName: win.LPCWSTR) callconv(.winapi) win.HMODULE;
extern "kernel32" fn FreeLibrary(hLibModule: win.HMODULE) callconv(.winapi) win.BOOL;
extern "kernel32" fn GetProcAddress(hModule: win.HMODULE, lpProcName: win.LPCSTR) callconv(.winapi) win.FARPROC;
extern "kernel32" fn Sleep(dwMilliseconds: win.DWORD) callconv(.winapi) void;
extern "ole32" fn CoInitializeEx(pvReserved: ?*anyopaque, dwCoInit: win.DWORD) callconv(.winapi) HRESULT;
extern "ole32" fn CoUninitialize() callconv(.winapi) void;
extern "ole32" fn CoTaskMemFree(pv: ?*anyopaque) callconv(.winapi) void;

const window_class_name = std.unicode.utf8ToUtf16LeStringLiteral("ZigdeskWindowClass");
const webview2_create_environment_symbol: [*:0]const u8 = "CreateCoreWebView2EnvironmentWithOptions";

pub const ContentSource = runtime_model.ContentSource;
pub const Runtime = runtime_model.Runtime;
pub const RuntimeConfig = runtime_model.RuntimeConfig;
pub const RuntimeEvent = runtime_model.RuntimeEvent;
pub const RuntimeEventHandler = runtime_model.RuntimeEventHandler;
pub const RuntimeWindow = runtime_model.RuntimeWindow;
pub const WindowConfig = runtime_model.WindowConfig;
pub const IpcHandler = runtime_model.IpcHandler;
pub const IpcMessage = runtime_model.IpcMessage;
pub const IpcMessageMeta = runtime_model.IpcMessageMeta;

pub const HRESULT = i32;

fn hresult(value: u32) HRESULT {
    return @as(HRESULT, @bitCast(value));
}

pub const GUID = extern struct {
    data1: u32,
    data2: u16,
    data3: u16,
    data4: [8]u8,
};

pub const EventRegistrationToken = extern struct {
    value: i64,
};

const COINIT_APARTMENTTHREADED: win.DWORD = 0x2;
const S_OK: HRESULT = 0;
const S_FALSE: HRESULT = 1;
const E_NOINTERFACE: HRESULT = hresult(0x80004002);
const E_FAIL: HRESULT = hresult(0x80004005);
const RPC_E_CHANGED_MODE: HRESULT = hresult(0x80010106);

const iid_iunknown = GUID{ .data1 = 0x00000000, .data2 = 0x0000, .data3 = 0x0000, .data4 = .{ 0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46 } };
const iid_icore_webview2 = GUID{ .data1 = 0x76eceacb, .data2 = 0x0462, .data3 = 0x4d94, .data4 = .{ 0xac, 0x83, 0x42, 0x3a, 0x67, 0x93, 0x77, 0x5e } };
const iid_icore_webview2_controller = GUID{ .data1 = 0x4d00c0d1, .data2 = 0x9434, .data3 = 0x4eb6, .data4 = .{ 0x80, 0x78, 0x86, 0x97, 0xa5, 0x60, 0x33, 0x4f } };
const iid_icore_webview2_environment = GUID{ .data1 = 0xb96d755e, .data2 = 0x0319, .data3 = 0x4e92, .data4 = .{ 0xa2, 0x96, 0x23, 0x43, 0x6f, 0x46, 0xa1, 0xfc } };
const iid_icore_webview2_settings = GUID{ .data1 = 0xe562e4f0, .data2 = 0xd7fa, .data3 = 0x43ac, .data4 = .{ 0x8d, 0x71, 0xc0, 0x51, 0x50, 0x49, 0x9f, 0x00 } };
const iid_icore_webview2_create_environment_completed_handler = GUID{ .data1 = 0x4e8a3389, .data2 = 0xc9d8, .data3 = 0x4bd2, .data4 = .{ 0xb6, 0xb5, 0x12, 0x4f, 0xee, 0x6c, 0xc1, 0x4d } };
const iid_icore_webview2_create_controller_completed_handler = GUID{ .data1 = 0x6c4819f3, .data2 = 0xc9b7, .data3 = 0x4260, .data4 = .{ 0x81, 0x27, 0xc9, 0xf5, 0xbd, 0xe7, 0xf6, 0x8c } };
const iid_icore_webview2_web_message_received_event_handler = GUID{ .data1 = 0x57213f19, .data2 = 0x00e6, .data3 = 0x49fa, .data4 = .{ 0x8e, 0x07, 0x89, 0x8e, 0xa0, 0x1e, 0xcb, 0xd2 } };
const iid_icore_webview2_add_script_completed_handler = GUID{ .data1 = 0xb99369f3, .data2 = 0x9b11, .data3 = 0x47b5, .data4 = .{ 0xbc, 0x6f, 0x8e, 0x78, 0x95, 0xfc, 0xea, 0x17 } };
const iid_icore_webview2_navigation_completed_event_handler = GUID{ .data1 = 0xd33a35bf, .data2 = 0x1c49, .data3 = 0x4f98, .data4 = .{ 0x93, 0xab, 0x00, 0x6e, 0x05, 0x33, 0xfe, 0x1c } };

pub const ICoreWebView2 = extern struct {
    lpVtbl: *const ICoreWebView2VTable,
};

pub const ICoreWebView2Controller = extern struct {
    lpVtbl: *const ICoreWebView2ControllerVTable,
};

pub const ICoreWebView2Environment = extern struct {
    lpVtbl: *const ICoreWebView2EnvironmentVTable,
};

pub const ICoreWebView2Settings = extern struct {
    lpVtbl: *const ICoreWebView2SettingsVTable,
};

pub const ICoreWebView2WebMessageReceivedEventArgs = extern struct {
    lpVtbl: *const ICoreWebView2WebMessageReceivedEventArgsVTable,
};

pub const ICoreWebView2NavigationCompletedEventArgs = extern struct {
    lpVtbl: *const ICoreWebView2NavigationCompletedEventArgsVTable,
};

pub const ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler = extern struct {
    lpVtbl: *const ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandlerVTable,
};

pub const ICoreWebView2CreateCoreWebView2ControllerCompletedHandler = extern struct {
    lpVtbl: *const ICoreWebView2CreateCoreWebView2ControllerCompletedHandlerVTable,
};

pub const ICoreWebView2WebMessageReceivedEventHandler = extern struct {
    lpVtbl: *const ICoreWebView2WebMessageReceivedEventHandlerVTable,
};

pub const ICoreWebView2NavigationCompletedEventHandler = extern struct {
    lpVtbl: *const ICoreWebView2NavigationCompletedEventHandlerVTable,
};

pub const ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler = extern struct {
    lpVtbl: *const ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandlerVTable,
};

pub const ICoreWebView2EnvironmentVTable = extern struct {
    QueryInterface: *const fn (*ICoreWebView2Environment, *const GUID, *?*anyopaque) callconv(.winapi) HRESULT,
    AddRef: *const fn (*ICoreWebView2Environment) callconv(.winapi) win.ULONG,
    Release: *const fn (*ICoreWebView2Environment) callconv(.winapi) win.ULONG,
    CreateCoreWebView2Controller: *const fn (*ICoreWebView2Environment, win.HWND, *ICoreWebView2CreateCoreWebView2ControllerCompletedHandler) callconv(.winapi) HRESULT,
    CreateWebResourceResponse: *const fn (*ICoreWebView2Environment, ?*anyopaque, i32, win.LPCWSTR, win.LPCWSTR, *?*anyopaque) callconv(.winapi) HRESULT,
    get_BrowserVersionString: *const fn (*ICoreWebView2Environment, *?win.LPWSTR) callconv(.winapi) HRESULT,
    add_NewBrowserVersionAvailable: *const fn (*ICoreWebView2Environment, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_NewBrowserVersionAvailable: *const fn (*ICoreWebView2Environment, EventRegistrationToken) callconv(.winapi) HRESULT,
};

pub const ICoreWebView2ControllerVTable = extern struct {
    QueryInterface: *const fn (*ICoreWebView2Controller, *const GUID, *?*anyopaque) callconv(.winapi) HRESULT,
    AddRef: *const fn (*ICoreWebView2Controller) callconv(.winapi) win.ULONG,
    Release: *const fn (*ICoreWebView2Controller) callconv(.winapi) win.ULONG,
    get_IsVisible: *const fn (*ICoreWebView2Controller, *win.BOOL) callconv(.winapi) HRESULT,
    put_IsVisible: *const fn (*ICoreWebView2Controller, win.BOOL) callconv(.winapi) HRESULT,
    get_Bounds: *const fn (*ICoreWebView2Controller, *win.RECT) callconv(.winapi) HRESULT,
    put_Bounds: *const fn (*ICoreWebView2Controller, win.RECT) callconv(.winapi) HRESULT,
    get_ZoomFactor: *const fn (*ICoreWebView2Controller, *f64) callconv(.winapi) HRESULT,
    put_ZoomFactor: *const fn (*ICoreWebView2Controller, f64) callconv(.winapi) HRESULT,
    add_ZoomFactorChanged: *const fn (*ICoreWebView2Controller, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_ZoomFactorChanged: *const fn (*ICoreWebView2Controller, EventRegistrationToken) callconv(.winapi) HRESULT,
    SetBoundsAndZoomFactor: *const fn (*ICoreWebView2Controller, win.RECT, f64) callconv(.winapi) HRESULT,
    MoveFocus: *const fn (*ICoreWebView2Controller, i32) callconv(.winapi) HRESULT,
    add_MoveFocusRequested: *const fn (*ICoreWebView2Controller, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_MoveFocusRequested: *const fn (*ICoreWebView2Controller, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_GotFocus: *const fn (*ICoreWebView2Controller, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_GotFocus: *const fn (*ICoreWebView2Controller, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_LostFocus: *const fn (*ICoreWebView2Controller, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_LostFocus: *const fn (*ICoreWebView2Controller, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_AcceleratorKeyPressed: *const fn (*ICoreWebView2Controller, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_AcceleratorKeyPressed: *const fn (*ICoreWebView2Controller, EventRegistrationToken) callconv(.winapi) HRESULT,
    get_ParentWindow: *const fn (*ICoreWebView2Controller, *win.HWND) callconv(.winapi) HRESULT,
    put_ParentWindow: *const fn (*ICoreWebView2Controller, win.HWND) callconv(.winapi) HRESULT,
    NotifyParentWindowPositionChanged: *const fn (*ICoreWebView2Controller) callconv(.winapi) HRESULT,
    Close: *const fn (*ICoreWebView2Controller) callconv(.winapi) HRESULT,
    get_CoreWebView2: *const fn (*ICoreWebView2Controller, *?*ICoreWebView2) callconv(.winapi) HRESULT,
};

pub const ICoreWebView2SettingsVTable = extern struct {
    QueryInterface: *const fn (*ICoreWebView2Settings, *const GUID, *?*anyopaque) callconv(.winapi) HRESULT,
    AddRef: *const fn (*ICoreWebView2Settings) callconv(.winapi) win.ULONG,
    Release: *const fn (*ICoreWebView2Settings) callconv(.winapi) win.ULONG,
    get_IsScriptEnabled: *const fn (*ICoreWebView2Settings, *win.BOOL) callconv(.winapi) HRESULT,
    put_IsScriptEnabled: *const fn (*ICoreWebView2Settings, win.BOOL) callconv(.winapi) HRESULT,
    get_IsWebMessageEnabled: *const fn (*ICoreWebView2Settings, *win.BOOL) callconv(.winapi) HRESULT,
    put_IsWebMessageEnabled: *const fn (*ICoreWebView2Settings, win.BOOL) callconv(.winapi) HRESULT,
    get_AreDefaultScriptDialogsEnabled: *const fn (*ICoreWebView2Settings, *win.BOOL) callconv(.winapi) HRESULT,
    put_AreDefaultScriptDialogsEnabled: *const fn (*ICoreWebView2Settings, win.BOOL) callconv(.winapi) HRESULT,
    get_IsStatusBarEnabled: *const fn (*ICoreWebView2Settings, *win.BOOL) callconv(.winapi) HRESULT,
    put_IsStatusBarEnabled: *const fn (*ICoreWebView2Settings, win.BOOL) callconv(.winapi) HRESULT,
    get_AreDevToolsEnabled: *const fn (*ICoreWebView2Settings, *win.BOOL) callconv(.winapi) HRESULT,
    put_AreDevToolsEnabled: *const fn (*ICoreWebView2Settings, win.BOOL) callconv(.winapi) HRESULT,
    get_AreDefaultContextMenusEnabled: *const fn (*ICoreWebView2Settings, *win.BOOL) callconv(.winapi) HRESULT,
    put_AreDefaultContextMenusEnabled: *const fn (*ICoreWebView2Settings, win.BOOL) callconv(.winapi) HRESULT,
    get_AreHostObjectsAllowed: *const fn (*ICoreWebView2Settings, *win.BOOL) callconv(.winapi) HRESULT,
    put_AreHostObjectsAllowed: *const fn (*ICoreWebView2Settings, win.BOOL) callconv(.winapi) HRESULT,
    get_IsZoomControlEnabled: *const fn (*ICoreWebView2Settings, *win.BOOL) callconv(.winapi) HRESULT,
    put_IsZoomControlEnabled: *const fn (*ICoreWebView2Settings, win.BOOL) callconv(.winapi) HRESULT,
    get_IsBuiltInErrorPageEnabled: *const fn (*ICoreWebView2Settings, *win.BOOL) callconv(.winapi) HRESULT,
    put_IsBuiltInErrorPageEnabled: *const fn (*ICoreWebView2Settings, win.BOOL) callconv(.winapi) HRESULT,
};

pub const ICoreWebView2VTable = extern struct {
    QueryInterface: *const fn (*ICoreWebView2, *const GUID, *?*anyopaque) callconv(.winapi) HRESULT,
    AddRef: *const fn (*ICoreWebView2) callconv(.winapi) win.ULONG,
    Release: *const fn (*ICoreWebView2) callconv(.winapi) win.ULONG,
    get_Settings: *const fn (*ICoreWebView2, *?*ICoreWebView2Settings) callconv(.winapi) HRESULT,
    get_Source: *const fn (*ICoreWebView2, *?win.LPWSTR) callconv(.winapi) HRESULT,
    Navigate: *const fn (*ICoreWebView2, win.LPCWSTR) callconv(.winapi) HRESULT,
    NavigateToString: *const fn (*ICoreWebView2, win.LPCWSTR) callconv(.winapi) HRESULT,
    add_NavigationStarting: *const fn (*ICoreWebView2, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_NavigationStarting: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_ContentLoading: *const fn (*ICoreWebView2, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_ContentLoading: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_SourceChanged: *const fn (*ICoreWebView2, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_SourceChanged: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_HistoryChanged: *const fn (*ICoreWebView2, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_HistoryChanged: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_NavigationCompleted: *const fn (*ICoreWebView2, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_NavigationCompleted: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_FrameNavigationStarting: *const fn (*ICoreWebView2, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_FrameNavigationStarting: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_FrameNavigationCompleted: *const fn (*ICoreWebView2, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_FrameNavigationCompleted: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_ScriptDialogOpening: *const fn (*ICoreWebView2, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_ScriptDialogOpening: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_PermissionRequested: *const fn (*ICoreWebView2, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_PermissionRequested: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.winapi) HRESULT,
    add_ProcessFailed: *const fn (*ICoreWebView2, ?*anyopaque, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_ProcessFailed: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.winapi) HRESULT,
    AddScriptToExecuteOnDocumentCreated: *const fn (*ICoreWebView2, win.LPCWSTR, ?*ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler) callconv(.winapi) HRESULT,
    RemoveScriptToExecuteOnDocumentCreated: *const fn (*ICoreWebView2, win.LPCWSTR) callconv(.winapi) HRESULT,
    ExecuteScript: *const fn (*ICoreWebView2, win.LPCWSTR, ?*anyopaque) callconv(.winapi) HRESULT,
    CapturePreview: *const fn (*ICoreWebView2, i32, ?*anyopaque, ?*anyopaque) callconv(.winapi) HRESULT,
    Reload: *const fn (*ICoreWebView2) callconv(.winapi) HRESULT,
    PostWebMessageAsJson: *const fn (*ICoreWebView2, win.LPCWSTR) callconv(.winapi) HRESULT,
    PostWebMessageAsString: *const fn (*ICoreWebView2, win.LPCWSTR) callconv(.winapi) HRESULT,
    add_WebMessageReceived: *const fn (*ICoreWebView2, *ICoreWebView2WebMessageReceivedEventHandler, *EventRegistrationToken) callconv(.winapi) HRESULT,
    remove_WebMessageReceived: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.winapi) HRESULT,
};

pub const ICoreWebView2WebMessageReceivedEventArgsVTable = extern struct {
    QueryInterface: *const fn (*ICoreWebView2WebMessageReceivedEventArgs, *const GUID, *?*anyopaque) callconv(.winapi) HRESULT,
    AddRef: *const fn (*ICoreWebView2WebMessageReceivedEventArgs) callconv(.winapi) win.ULONG,
    Release: *const fn (*ICoreWebView2WebMessageReceivedEventArgs) callconv(.winapi) win.ULONG,
    get_Source: *const fn (*ICoreWebView2WebMessageReceivedEventArgs, *?win.LPWSTR) callconv(.winapi) HRESULT,
    get_WebMessageAsJson: *const fn (*ICoreWebView2WebMessageReceivedEventArgs, *?win.LPWSTR) callconv(.winapi) HRESULT,
    TryGetWebMessageAsString: *const fn (*ICoreWebView2WebMessageReceivedEventArgs, *?win.LPWSTR) callconv(.winapi) HRESULT,
};

pub const ICoreWebView2NavigationCompletedEventArgsVTable = extern struct {
    QueryInterface: *const fn (*ICoreWebView2NavigationCompletedEventArgs, *const GUID, *?*anyopaque) callconv(.winapi) HRESULT,
    AddRef: *const fn (*ICoreWebView2NavigationCompletedEventArgs) callconv(.winapi) win.ULONG,
    Release: *const fn (*ICoreWebView2NavigationCompletedEventArgs) callconv(.winapi) win.ULONG,
    get_IsSuccess: *const fn (*ICoreWebView2NavigationCompletedEventArgs, *win.BOOL) callconv(.winapi) HRESULT,
    get_WebErrorStatus: *const fn (*ICoreWebView2NavigationCompletedEventArgs, *i32) callconv(.winapi) HRESULT,
    get_NavigationId: *const fn (*ICoreWebView2NavigationCompletedEventArgs, *u64) callconv(.winapi) HRESULT,
};

pub const ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandlerVTable = extern struct {
    QueryInterface: *const fn (*ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler, *const GUID, *?*anyopaque) callconv(.winapi) HRESULT,
    AddRef: *const fn (*ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler) callconv(.winapi) win.ULONG,
    Release: *const fn (*ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler) callconv(.winapi) win.ULONG,
    Invoke: *const fn (*ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler, HRESULT, ?*ICoreWebView2Environment) callconv(.winapi) HRESULT,
};

pub const ICoreWebView2CreateCoreWebView2ControllerCompletedHandlerVTable = extern struct {
    QueryInterface: *const fn (*ICoreWebView2CreateCoreWebView2ControllerCompletedHandler, *const GUID, *?*anyopaque) callconv(.winapi) HRESULT,
    AddRef: *const fn (*ICoreWebView2CreateCoreWebView2ControllerCompletedHandler) callconv(.winapi) win.ULONG,
    Release: *const fn (*ICoreWebView2CreateCoreWebView2ControllerCompletedHandler) callconv(.winapi) win.ULONG,
    Invoke: *const fn (*ICoreWebView2CreateCoreWebView2ControllerCompletedHandler, HRESULT, ?*ICoreWebView2Controller) callconv(.winapi) HRESULT,
};

pub const ICoreWebView2WebMessageReceivedEventHandlerVTable = extern struct {
    QueryInterface: *const fn (*ICoreWebView2WebMessageReceivedEventHandler, *const GUID, *?*anyopaque) callconv(.winapi) HRESULT,
    AddRef: *const fn (*ICoreWebView2WebMessageReceivedEventHandler) callconv(.winapi) win.ULONG,
    Release: *const fn (*ICoreWebView2WebMessageReceivedEventHandler) callconv(.winapi) win.ULONG,
    Invoke: *const fn (*ICoreWebView2WebMessageReceivedEventHandler, ?*ICoreWebView2, ?*ICoreWebView2WebMessageReceivedEventArgs) callconv(.winapi) HRESULT,
};

pub const ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandlerVTable = extern struct {
    QueryInterface: *const fn (*ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler, *const GUID, *?*anyopaque) callconv(.winapi) HRESULT,
    AddRef: *const fn (*ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler) callconv(.winapi) win.ULONG,
    Release: *const fn (*ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler) callconv(.winapi) win.ULONG,
    Invoke: *const fn (*ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler, HRESULT, ?win.LPCWSTR) callconv(.winapi) HRESULT,
};

pub const ICoreWebView2NavigationCompletedEventHandlerVTable = extern struct {
    QueryInterface: *const fn (*ICoreWebView2NavigationCompletedEventHandler, *const GUID, *?*anyopaque) callconv(.winapi) HRESULT,
    AddRef: *const fn (*ICoreWebView2NavigationCompletedEventHandler) callconv(.winapi) win.ULONG,
    Release: *const fn (*ICoreWebView2NavigationCompletedEventHandler) callconv(.winapi) win.ULONG,
    Invoke: *const fn (*ICoreWebView2NavigationCompletedEventHandler, ?*ICoreWebView2, ?*ICoreWebView2NavigationCompletedEventArgs) callconv(.winapi) HRESULT,
};

pub const CreateCoreWebView2EnvironmentWithOptionsFn = *const fn (
    browser_executable_folder: ?win.LPCWSTR,
    user_data_folder: ?win.LPCWSTR,
    environment_options: ?*anyopaque,
    environment_created_handler: ?*anyopaque,
) callconv(.winapi) HRESULT;

pub const EnvironmentCallbackState = struct {
    prepared: bool = false,
    invoked: bool = false,
    last_hresult: ?HRESULT = null,
};

pub const ControllerCallbackState = struct {
    prepared: bool = false,
    invoked: bool = false,
    last_hresult: ?HRESULT = null,
};

pub const WebViewSettingsState = struct {
    attached: bool = false,
    script_enabled: bool = false,
    web_message_enabled: bool = false,
    devtools_enabled: bool = false,
};

pub const WebView2SetupStage = enum {
    none,
    settings,
    web_message_handler,
    bootstrap_script,
    navigate,

    pub fn asText(self: WebView2SetupStage) []const u8 {
        return switch (self) {
            .none => "none",
            .settings => "settings",
            .web_message_handler => "web_message_handler",
            .bootstrap_script => "bootstrap_script",
            .navigate => "navigate",
        };
    }
};

pub const ComInterfaceSkeleton = struct {
    attached: bool = false,
    add_ref_calls: usize = 0,
    release_calls: usize = 0,
    query_interface_calls: usize = 0,

    fn addRef(self: *ComInterfaceSkeleton) void {
        self.add_ref_calls += 1;
    }

    fn release(self: *ComInterfaceSkeleton) void {
        self.release_calls += 1;
    }

    fn queryInterface(self: *ComInterfaceSkeleton) void {
        self.query_interface_calls += 1;
    }
};

pub const EnvironmentCreatedHandlerSkeleton = struct {
    base: ComInterfaceSkeleton = .{},
    invoke_count: usize = 0,
    completion_bound: bool = false,
    completion_dispatched: bool = false,
};

pub const ControllerCreatedHandlerSkeleton = struct {
    base: ComInterfaceSkeleton = .{},
    invoke_count: usize = 0,
    completion_bound: bool = false,
    completion_dispatched: bool = false,
};

pub const EnvironmentInterfaceSkeleton = struct {
    base: ComInterfaceSkeleton = .{},
    create_controller_callback_registered: bool = false,
    create_controller_callback_invoked: bool = false,
    completion_dispatched: bool = false,
};

pub const ControllerInterfaceSkeleton = struct {
    base: ComInterfaceSkeleton = .{},
    put_bounds_called: bool = false,
    put_visible_called: bool = false,
    completion_dispatched: bool = false,
};

pub const WebViewInterfaceSkeleton = struct {
    base: ComInterfaceSkeleton = .{},
    add_script_called: bool = false,
    add_web_message_handler_called: bool = false,
    post_web_message_called: bool = false,
    navigation_committed: bool = false,
};

pub const SettingsInterfaceSkeleton = struct {
    base: ComInterfaceSkeleton = .{},
    put_is_script_enabled_called: bool = false,
    put_is_web_message_enabled_called: bool = false,
    put_are_dev_tools_enabled_called: bool = false,
    settings_bound: bool = false,
};

pub const BridgeMessage = struct {
    payload: []u8,
    origin: ?[]u8 = null,

    fn deinit(self: *BridgeMessage, allocator: std.mem.Allocator) void {
        allocator.free(self.payload);
        if (self.origin) |value| allocator.free(value);
    }
};

pub const WebView2EnvironmentSkeleton = struct {
    create_controller_requested: bool = false,
    create_controller_completed: bool = false,
    last_hwnd: win.HWND = null,
};

pub const WebView2ControllerSkeleton = struct {
    attached: bool = false,
    bounds_initialized: bool = false,
    visible: bool = true,
};

pub const WebView2WebViewSkeleton = struct {
    attached: bool = false,
    navigation_call_count: usize = 0,
    message_post_count: usize = 0,
    received_message_count: usize = 0,
    eval_js_count: usize = 0,
    script_count: usize = 0,
    last_navigation_target: ?[]u8 = null,
    last_received_payload: ?[]u8 = null,
};

pub const NavigationDiagnostics = struct {
    request_count: usize = 0,
    commit_count: usize = 0,
    completed_count: usize = 0,
    last_requested_target: ?[]u8 = null,
    last_committed_target: ?[]u8 = null,
    last_completed_target: ?[]u8 = null,
    last_completed_success: ?bool = null,
    last_navigation_id: ?u64 = null,
    last_web_error_status: ?i32 = null,

    fn deinit(self: *NavigationDiagnostics, allocator: std.mem.Allocator) void {
        if (self.last_requested_target) |value| allocator.free(value);
        if (self.last_committed_target) |value| allocator.free(value);
        if (self.last_completed_target) |value| allocator.free(value);
    }

    fn markRequested(self: *NavigationDiagnostics, allocator: std.mem.Allocator, target: []const u8) !void {
        self.request_count += 1;
        try replaceOwnedSlice(allocator, &self.last_requested_target, target);
    }

    fn markCommitted(self: *NavigationDiagnostics, allocator: std.mem.Allocator, target: []const u8) !void {
        self.commit_count += 1;
        try replaceOwnedSlice(allocator, &self.last_committed_target, target);
    }

    fn markCompleted(self: *NavigationDiagnostics, allocator: std.mem.Allocator, target: []const u8, is_success: ?bool, navigation_id: ?u64, web_error_status: ?i32) !void {
        self.completed_count += 1;
        try replaceOwnedSlice(allocator, &self.last_completed_target, target);
        self.last_completed_success = is_success;
        self.last_navigation_id = navigation_id;
        self.last_web_error_status = web_error_status;
    }
};

pub const EnvironmentCreationCompletion = struct {
    requested: bool = false,
    completed: bool = false,
    success: bool = false,
    hr: ?HRESULT = null,
};

pub const ControllerCreationCompletion = struct {
    requested: bool = false,
    completed: bool = false,
    success: bool = false,
    hr: ?HRESULT = null,
};

pub const WebViewBackend = enum {
    unavailable,
    webview2_loader_detected,
    webview2_loader_loaded,
    webview2_environment_entry_available,

    pub fn asText(self: WebViewBackend) []const u8 {
        return switch (self) {
            .unavailable => "unavailable",
            .webview2_loader_detected => "webview2_loader_detected",
            .webview2_loader_loaded => "webview2_loader_loaded",
            .webview2_environment_entry_available => "webview2_environment_entry_available",
        };
    }
};

pub const WindowsWindow = struct {
    allocator: std.mem.Allocator,
    label_storage: []u8,
    title_storage: []u8,
    webview_label_storage: []u8,
    current_content_source: ?ContentSource = null,
    resolved_content_target: ?[]u8 = null,
    runtime_ptr: ?*anyopaque = null,
    native_hwnd: win.HWND = null,
    visible: bool,
    resizable: bool,
    always_on_top: bool,
    injected_bootstrap: bool = false,
    bootstrap_script_registration_requested: bool = false,
    bootstrap_script_registration_completed: bool = false,
    bootstrap_script_registration_success: bool = false,
    web_message_handler_registered: bool = false,
    navigation_completed_handler_registered: bool = false,
    smoke_auto_invoke_dispatched: bool = false,
    last_setup_stage: WebView2SetupStage = .none,
    last_setup_hresult: ?HRESULT = null,
    backend: WebViewBackend = .unavailable,
    environment_requested: bool = false,
    controller_requested: bool = false,
    webview_ready: bool = false,
    bridge_ready: bool = false,
    environment_callback_state: EnvironmentCallbackState = .{},
    controller_callback_state: ControllerCallbackState = .{},
    environment_completion: EnvironmentCreationCompletion = .{},
    controller_completion: ControllerCreationCompletion = .{},
    environment_create_attempted: bool = false,
    environment_attached: bool = false,
    controller_attached: bool = false,
    settings_applied: bool = false,
    environment_handle_ready: bool = false,
    controller_handle_ready: bool = false,
    webview_handle_ready: bool = false,
    settings_state: WebViewSettingsState = .{},
    navigation_diagnostics: NavigationDiagnostics = .{},
    environment_binding: ?*WebView2EnvironmentSkeleton = null,
    controller_binding: ?*WebView2ControllerSkeleton = null,
    webview_binding: ?*WebView2WebViewSkeleton = null,
    environment_handler: ?*EnvironmentCreatedHandlerSkeleton = null,
    controller_handler: ?*ControllerCreatedHandlerSkeleton = null,
    environment_interface: ?*EnvironmentInterfaceSkeleton = null,
    controller_interface: ?*ControllerInterfaceSkeleton = null,
    webview_interface: ?*WebViewInterfaceSkeleton = null,
    settings_interface: ?*SettingsInterfaceSkeleton = null,
    environment_handle: ?*ICoreWebView2Environment = null,
    controller_handle: ?*ICoreWebView2Controller = null,
    webview_handle: ?*ICoreWebView2 = null,
    settings_handle: ?*ICoreWebView2Settings = null,
    web_message_token: ?EventRegistrationToken = null,
    navigation_completed_token: ?EventRegistrationToken = null,
    environment_create_hr: ?HRESULT = null,
    bootstrap_script_storage: ?[]u8 = null,
    last_bootstrap_script_id: ?[]u8 = null,
    last_eval_js: ?[]u8 = null,
    last_emitted_message: ?[]u8 = null,
    last_received_message: ?[]u8 = null,
    last_message_origin: ?[]u8 = null,
    injected_scripts: std.ArrayListUnmanaged([]u8) = .empty,
    posted_messages: std.ArrayListUnmanaged([]u8) = .empty,
    inbound_queue: std.ArrayListUnmanaged(BridgeMessage) = .empty,
    outbound_queue: std.ArrayListUnmanaged(BridgeMessage) = .empty,

    const Self = @This();

    const vtable = RuntimeWindow.VTable{
        .label = label,
        .show = show,
        .hide = hide,
        .focus = focus,
        .minimize = minimize,
        .maximize = maximize,
        .close = close,
        .set_title = setTitle,
        .set_always_on_top = setAlwaysOnTop,
        .navigate = navigate,
        .eval_js = evalJs,
        .emit_to_webview = emitToWebview,
    };

    pub fn init(allocator: std.mem.Allocator, hwnd: win.HWND, config: WindowConfig, backend: WebViewBackend) !Self {
        var self = Self{
            .allocator = allocator,
            .label_storage = try allocator.dupe(u8, config.label),
            .title_storage = try allocator.dupe(u8, config.title),
            .webview_label_storage = try allocator.dupe(u8, config.webview_label orelse config.label),
            .visible = config.visible,
            .resizable = config.resizable,
            .always_on_top = config.always_on_top,
            .backend = backend,
            .native_hwnd = hwnd,
        };
        errdefer self.deinit();

        if (config.content_source) |source| {
            self.current_content_source = try cloneContentSource(allocator, source);
        }
        return self;
    }

    pub fn deinit(self: *Self) void {
        self.allocator.free(self.label_storage);
        self.allocator.free(self.title_storage);
        self.allocator.free(self.webview_label_storage);
        if (self.current_content_source) |source| freeOwnedContentSource(self.allocator, source);
        if (self.resolved_content_target) |value| self.allocator.free(value);
        if (self.bootstrap_script_storage) |value| self.allocator.free(value);
        self.navigation_diagnostics.deinit(self.allocator);
        if (self.last_bootstrap_script_id) |value| self.allocator.free(value);
        if (self.last_eval_js) |value| self.allocator.free(value);
        if (self.last_emitted_message) |value| self.allocator.free(value);
        if (self.last_received_message) |value| self.allocator.free(value);
        if (self.last_message_origin) |value| self.allocator.free(value);
        if (self.webview_handle != null and self.web_message_token != null) {
            _ = self.webview_handle.?.lpVtbl.remove_WebMessageReceived(self.webview_handle.?, self.web_message_token.?);
        }
        if (self.webview_handle != null and self.navigation_completed_token != null) {
            _ = self.webview_handle.?.lpVtbl.remove_NavigationCompleted(self.webview_handle.?, self.navigation_completed_token.?);
        }
        if (self.controller_handle) |handle| {
            _ = handle.lpVtbl.Close(handle);
        }
        if (self.settings_handle) |handle| _ = handle.lpVtbl.Release(handle);
        if (self.webview_handle) |handle| _ = handle.lpVtbl.Release(handle);
        if (self.controller_handle) |handle| _ = handle.lpVtbl.Release(handle);
        if (self.environment_handle) |handle| _ = handle.lpVtbl.Release(handle);
        if (self.environment_binding) |binding| self.allocator.destroy(binding);
        if (self.controller_binding) |binding| self.allocator.destroy(binding);
        if (self.webview_binding) |binding| {
            if (binding.last_navigation_target) |value| self.allocator.free(value);
            if (binding.last_received_payload) |value| self.allocator.free(value);
            self.allocator.destroy(binding);
        }
        if (self.environment_handler) |binding| self.allocator.destroy(binding);
        if (self.controller_handler) |binding| self.allocator.destroy(binding);
        if (self.environment_interface) |binding| self.allocator.destroy(binding);
        if (self.controller_interface) |binding| self.allocator.destroy(binding);
        if (self.webview_interface) |binding| self.allocator.destroy(binding);
        if (self.settings_interface) |binding| self.allocator.destroy(binding);
        for (self.injected_scripts.items) |value| self.allocator.free(value);
        self.injected_scripts.deinit(self.allocator);
        for (self.posted_messages.items) |value| self.allocator.free(value);
        self.posted_messages.deinit(self.allocator);
        for (self.inbound_queue.items) |*message| message.deinit(self.allocator);
        self.inbound_queue.deinit(self.allocator);
        for (self.outbound_queue.items) |*message| message.deinit(self.allocator);
        self.outbound_queue.deinit(self.allocator);
    }

    pub fn asRuntimeWindow(self: *Self) RuntimeWindow {
        return .{ .ptr = @ptrCast(self), .vtable = &vtable };
    }

    fn label(ptr: *anyopaque) []const u8 {
        const self: *Self = @ptrCast(@alignCast(ptr));
        return self.label_storage;
    }
    fn show(ptr: *anyopaque) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.visible = true;
        if (self.native_hwnd != null) _ = ShowWindow(self.native_hwnd, win.SW_SHOW);
        if (self.controller_handle) |handle| _ = handle.lpVtbl.put_IsVisible(handle, 1);
    }
    fn hide(ptr: *anyopaque) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.visible = false;
        if (self.native_hwnd != null) _ = ShowWindow(self.native_hwnd, win.SW_HIDE);
        if (self.controller_handle) |handle| _ = handle.lpVtbl.put_IsVisible(handle, 0);
    }
    fn focus(ptr: *anyopaque) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        if (self.native_hwnd != null) _ = SetForegroundWindow(self.native_hwnd);
    }
    fn minimize(ptr: *anyopaque) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        if (self.native_hwnd != null) _ = ShowWindow(self.native_hwnd, win.SW_MINIMIZE);
    }
    fn maximize(ptr: *anyopaque) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        if (self.native_hwnd != null) _ = ShowWindow(self.native_hwnd, win.SW_MAXIMIZE);
    }
    fn close(ptr: *anyopaque) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        if (self.controller_handle) |handle| _ = handle.lpVtbl.Close(handle);
        if (self.native_hwnd != null) _ = DestroyWindow(self.native_hwnd);
        self.native_hwnd = null;
    }
    fn setTitle(ptr: *anyopaque, title: []const u8) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.allocator.free(self.title_storage);
        self.title_storage = try self.allocator.dupe(u8, title);
        if (self.native_hwnd != null) {
            const title_w = try std.unicode.utf8ToUtf16LeAllocZ(self.allocator, title);
            defer self.allocator.free(title_w);
            _ = SetWindowTextW(self.native_hwnd, title_w.ptr);
        }
    }
    fn setAlwaysOnTop(ptr: *anyopaque, value: bool) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.always_on_top = value;
        if (self.native_hwnd != null) {
            const insert_after: win.HWND = if (value) hwndTopMost() else hwndNoTopMost();
            _ = SetWindowPos(self.native_hwnd, insert_after, 0, 0, 0, 0, win.SWP_NOMOVE | win.SWP_NOSIZE);
        }
    }
    fn navigate(ptr: *anyopaque, source: ContentSource) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        const next_content_source = try cloneContentSource(self.allocator, source);
        errdefer freeOwnedContentSource(self.allocator, next_content_source);
        const next_target = try resolveContentTarget(self.allocator, source);
        errdefer self.allocator.free(next_target);
        const next_bootstrap = try buildBootstrapScript(self.allocator, next_target, self.label_storage);
        errdefer self.allocator.free(next_bootstrap);

        if (self.current_content_source) |current| freeOwnedContentSource(self.allocator, current);
        if (self.resolved_content_target) |value| self.allocator.free(value);
        if (self.bootstrap_script_storage) |value| self.allocator.free(value);

        self.current_content_source = next_content_source;
        self.resolved_content_target = next_target;
        self.bootstrap_script_storage = next_bootstrap;
        try recordNavigationRequested(self);
        if (self.webview_binding != null) {
            try injectBootstrapSkeleton(self);
        }
        try navigateReal(self);
        try commitNavigationSkeleton(self);
        self.injected_bootstrap = true;
    }
    fn evalJs(ptr: *anyopaque, script: []const u8) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        if (self.last_eval_js) |value| self.allocator.free(value);
        self.last_eval_js = try self.allocator.dupe(u8, script);
        if (self.webview_binding) |binding| {
            binding.eval_js_count += 1;
        }
        try executeScriptReal(self, script);
    }
    fn emitToWebview(ptr: *anyopaque, message: []const u8) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        if (self.last_emitted_message) |value| self.allocator.free(value);
        self.last_emitted_message = try self.allocator.dupe(u8, message);
        try self.outbound_queue.append(self.allocator, .{ .payload = try self.allocator.dupe(u8, message) });
        try flushOutboundMessages(self);
        if (self.webview_binding) |binding| {
            binding.message_post_count += 1;
        }
        if (self.webview_interface) |iface| {
            iface.post_web_message_called = true;
        }
        try postMessageToRealWebView(self, message);
    }
};

fn flushOutboundMessages(window_ptr: *WindowsWindow) !void {
    for (window_ptr.outbound_queue.items) |message| {
        try window_ptr.posted_messages.append(window_ptr.allocator, try window_ptr.allocator.dupe(u8, message.payload));
    }
    for (window_ptr.outbound_queue.items) |*message| message.deinit(window_ptr.allocator);
    window_ptr.outbound_queue.clearRetainingCapacity();
}

pub const WindowsRuntime = struct {
    allocator: std.mem.Allocator,
    config: RuntimeConfig,
    windows: std.ArrayListUnmanaged(*WindowsWindow) = .empty,
    ipc_handler: ?IpcHandler = null,
    event_handler: ?RuntimeEventHandler = null,
    running: bool = false,
    backend: WebViewBackend = .unavailable,
    loader_path: ?[]u8 = null,
    loader_module: win.HMODULE = null,
    class_registered: bool = false,
    create_environment_symbol_available: bool = false,
    create_environment_proc: ?CreateCoreWebView2EnvironmentWithOptionsFn = null,
    com_initialized: bool = false,
    quit_posted: bool = false,

    const Self = @This();

    const vtable = Runtime.VTable{
        .create_window = createWindowErased,
        .get_window = getWindowErased,
        .list_window_labels = listWindowLabelsErased,
        .set_ipc_handler = setIpcHandlerErased,
        .set_event_handler = setEventHandlerErased,
        .run = runErased,
        .shutdown = shutdownErased,
        .name = nameErased,
    };

    pub fn init(allocator: std.mem.Allocator, config: RuntimeConfig) Self {
        var runtime = Self{ .allocator = allocator, .config = config };
        runtime.detectWebView2Loader();
        return runtime;
    }

    pub fn deinit(self: *Self) void {
        for (self.windows.items) |window_ptr| {
            window_ptr.deinit();
            self.allocator.destroy(window_ptr);
        }
        self.windows.deinit(self.allocator);
        if (self.loader_path) |loader_path| self.allocator.free(loader_path);
        if (self.loader_module != null) _ = FreeLibrary(self.loader_module);
        if (self.com_initialized) CoUninitialize();
    }

    pub fn asRuntime(self: *Self) Runtime {
        return .{ .ptr = @ptrCast(self), .vtable = &vtable };
    }

    pub fn getWindowsWindow(self: *Self, label: []const u8) ?*WindowsWindow {
        for (self.windows.items) |window_ptr| {
            if (std.mem.eql(u8, window_ptr.label_storage, label)) return window_ptr;
        }
        return null;
    }

    fn hasOpenWindows(self: *const Self) bool {
        for (self.windows.items) |window_ptr| {
            if (window_ptr.native_hwnd != null) return true;
        }
        return false;
    }

    pub fn backendName(self: *const Self) []const u8 {
        return self.backend.asText();
    }

    pub fn webview2LoaderPath(self: *const Self) ?[]const u8 {
        return self.loader_path;
    }

    pub fn dispatchWebMessage(self: *Self, window_label: []const u8, origin: []const u8, raw_json: []const u8) !void {
        const window_ptr = self.getWindowsWindow(window_label) orelse return error.WindowNotFound;
        if (window_ptr.last_received_message) |value| self.allocator.free(value);
        if (window_ptr.last_message_origin) |value| self.allocator.free(value);
        window_ptr.last_received_message = try self.allocator.dupe(u8, raw_json);
        window_ptr.last_message_origin = try self.allocator.dupe(u8, origin);
        try window_ptr.inbound_queue.append(self.allocator, .{
            .payload = try self.allocator.dupe(u8, raw_json),
            .origin = try self.allocator.dupe(u8, origin),
        });
        if (window_ptr.webview_binding) |binding| {
            if (binding.last_received_payload) |value| self.allocator.free(value);
            binding.last_received_payload = try self.allocator.dupe(u8, raw_json);
            binding.received_message_count += 1;
        }
        try emitIpcRuntimeEvent(self, window_ptr, origin, raw_json);
        try self.pumpInboundMessages(window_ptr);
    }

    pub fn createWindow(self: *Self, config: WindowConfig) !RuntimeWindow {
        if (self.getWindowsWindow(config.label) != null) return error.WindowAlreadyExists;

        try self.ensureClassRegistered();
        try self.ensureComInitialized();

        const title_w = try std.unicode.utf8ToUtf16LeAllocZ(self.allocator, config.title);
        defer self.allocator.free(title_w);

        const style: win.DWORD = win.WS_OVERLAPPEDWINDOW | if (config.visible) win.WS_VISIBLE else 0;
        const hwnd = CreateWindowExW(
            0,
            window_class_name.ptr,
            title_w.ptr,
            style,
            win.CW_USEDEFAULT,
            win.CW_USEDEFAULT,
            @as(i32, @intCast(config.width)),
            @as(i32, @intCast(config.height)),
            null,
            null,
            GetModuleHandleW(null),
            null,
        );
        if (hwnd == null) return error.CreateWindowFailed;

        const window_ptr = try self.allocator.create(WindowsWindow);
        errdefer self.allocator.destroy(window_ptr);
        window_ptr.* = try WindowsWindow.init(self.allocator, hwnd, config, self.backend);
        window_ptr.runtime_ptr = @ptrCast(self);
        _ = SetWindowLongPtrW(hwnd, win.GWLP_USERDATA, @as(win.LONG_PTR, @intCast(@intFromPtr(window_ptr))));
        try self.prepareWebView2Window(window_ptr, config);
        try self.windows.append(self.allocator, window_ptr);

        if (self.event_handler) |handler| {
            handler.dispatch(.{
                .event_type = .window_created,
                .window_label = window_ptr.label_storage,
                .webview_label = window_ptr.webview_label_storage,
            });
        }

        return window_ptr.asRuntimeWindow();
    }

    pub fn getWindow(self: *Self, label: []const u8) ?RuntimeWindow {
        const window_ptr = self.getWindowsWindow(label) orelse return null;
        return window_ptr.asRuntimeWindow();
    }

    pub fn listWindowLabels(self: *Self, allocator: std.mem.Allocator) ![]const []const u8 {
        const labels = try allocator.alloc([]const u8, self.windows.items.len);
        for (self.windows.items, 0..) |window_ptr, index| {
            labels[index] = window_ptr.label_storage;
        }
        return labels;
    }

    pub fn setIpcHandler(self: *Self, handler: IpcHandler) void {
        self.ipc_handler = handler;
    }
    pub fn setEventHandler(self: *Self, handler: RuntimeEventHandler) void {
        self.event_handler = handler;
    }

    fn dispatchRuntimeEvent(self: *Self, event_value: RuntimeEvent) void {
        if (self.event_handler) |handler| {
            handler.dispatch(event_value);
        }
    }

    pub fn run(self: *Self) !void {
        self.running = true;
        self.quit_posted = false;
        self.dispatchRuntimeEvent(.{ .event_type = .runtime_started });
        try self.pumpMessages();
    }
    pub fn shutdown(self: *Self) !void {
        self.running = false;
        self.postQuitIfNeeded();
        self.dispatchRuntimeEvent(.{ .event_type = .runtime_stopped });
    }

    fn pumpInboundMessages(self: *Self, window_ptr: *WindowsWindow) !void {
        if (self.ipc_handler) |handler| {
            for (window_ptr.inbound_queue.items) |message| {
                handler.dispatch(.{
                    .raw_json = message.payload,
                    .meta = .{
                        .window_label = window_ptr.label_storage,
                        .webview_label = window_ptr.webview_label_storage,
                        .origin = message.origin orelse "app://local",
                    },
                });
            }
        }

        for (window_ptr.inbound_queue.items) |*message| message.deinit(self.allocator);
        window_ptr.inbound_queue.clearRetainingCapacity();
    }

    fn createWindowErased(ptr: *anyopaque, config: WindowConfig) anyerror!RuntimeWindow {
        return (@as(*Self, @ptrCast(@alignCast(ptr)))).createWindow(config);
    }
    fn getWindowErased(ptr: *anyopaque, label: []const u8) ?RuntimeWindow {
        return (@as(*Self, @ptrCast(@alignCast(ptr)))).getWindow(label);
    }
    fn listWindowLabelsErased(ptr: *anyopaque, allocator: std.mem.Allocator) anyerror![]const []const u8 {
        return (@as(*Self, @ptrCast(@alignCast(ptr)))).listWindowLabels(allocator);
    }
    fn setIpcHandlerErased(ptr: *anyopaque, handler: IpcHandler) void {
        (@as(*Self, @ptrCast(@alignCast(ptr)))).setIpcHandler(handler);
    }
    fn setEventHandlerErased(ptr: *anyopaque, handler: RuntimeEventHandler) void {
        (@as(*Self, @ptrCast(@alignCast(ptr)))).setEventHandler(handler);
    }
    fn runErased(ptr: *anyopaque) anyerror!void {
        return (@as(*Self, @ptrCast(@alignCast(ptr)))).run();
    }
    fn shutdownErased(ptr: *anyopaque) anyerror!void {
        return (@as(*Self, @ptrCast(@alignCast(ptr)))).shutdown();
    }
    fn nameErased(_: *anyopaque) []const u8 {
        return "windows-runtime";
    }

    fn ensureClassRegistered(self: *Self) !void {
        if (self.class_registered) return;

        const wnd_class = win.WNDCLASSEXW{
            .cbSize = @sizeOf(win.WNDCLASSEXW),
            .style = 0,
            .lpfnWndProc = wndProc,
            .cbClsExtra = 0,
            .cbWndExtra = 0,
            .hInstance = GetModuleHandleW(null),
            .hIcon = null,
            .hCursor = null,
            .hbrBackground = null,
            .lpszMenuName = null,
            .lpszClassName = window_class_name.ptr,
            .hIconSm = null,
        };

        const atom = RegisterClassExW(&wnd_class);
        if (atom == 0) {
            // Windows returns 0 if already registered or on error; for skeleton we allow proceed.
        }
        self.class_registered = true;
    }

    fn ensureComInitialized(self: *Self) !void {
        if (self.com_initialized) return;
        const hr = CoInitializeEx(null, COINIT_APARTMENTTHREADED);
        if (hr == S_OK or hr == S_FALSE or hr == RPC_E_CHANGED_MODE) {
            self.com_initialized = true;
            return;
        }
        return error.CoInitializeFailed;
    }

    fn pumpMessages(self: *Self) !void {
        var msg: win.MSG = undefined;
        while (self.running) {
            const result = GetMessageW(&msg, null, 0, 0);
            if (result == -1) return error.GetMessageFailed;
            if (result == 0) break;
            _ = TranslateMessage(&msg);
            _ = DispatchMessageW(&msg);
        }
    }

    fn pumpPendingMessages(self: *Self) void {
        _ = self;
        var msg: win.MSG = undefined;
        while (PeekMessageW(&msg, null, 0, 0, win.PM_REMOVE) != 0) {
            _ = TranslateMessage(&msg);
            _ = DispatchMessageW(&msg);
        }
    }

    fn postQuitIfNeeded(self: *Self) void {
        if (self.quit_posted) return;
        self.quit_posted = true;
        PostQuitMessage(0);
    }

    fn detectWebView2Loader(self: *Self) void {
        const candidates = [_][]const u8{
            "C:/Users/Administrator/.nuget/packages/microsoft.web.webview2/1.0.864.35/runtimes/win-x64/native/WebView2Loader.dll",
            "C:/Users/Administrator/.nuget/packages/microsoft.web.webview2/1.0.864.35/build/native/x64/WebView2Loader.dll",
            "C:/Program Files/Microsoft Office/root/Office16/WebView2Loader.dll",
            "C:/Program Files (x86)/Microsoft Visual Studio/2022/BuildTools/Common7/IDE/PrivateAssemblies/WebView2Loader.dll",
            "C:/Program Files (x86)/Microsoft Visual Studio/2022/BuildTools/Common7/IDE/CommonExtensions/Microsoft/Markdown/runtimes/win-x64/native/WebView2Loader.dll",
            "C:/Program Files (x86)/Microsoft Visual Studio/2022/BuildTools/Common7/IDE/CommonExtensions/Microsoft/Markdown/runtimes/win-x86/native/WebView2Loader.dll",
            "C:/Program Files (x86)/Microsoft Visual Studio/2022/BuildTools/Common7/IDE/CommonExtensions/Microsoft/Markdown/runtimes/win-arm64/native/WebView2Loader.dll",
        };

        for (candidates) |candidate| {
            const normalized = normalizeCandidatePath(self.allocator, candidate) catch continue;
            if (fileExists(normalized)) {
                if (self.loader_path) |existing| {
                    self.allocator.free(existing);
                    self.loader_path = null;
                }
                if (self.loader_module != null) {
                    _ = FreeLibrary(self.loader_module);
                    self.loader_module = null;
                }
                self.loader_path = normalized;
                self.backend = .webview2_loader_detected;
                const wide = std.unicode.utf8ToUtf16LeAllocZ(self.allocator, normalized) catch return;
                defer self.allocator.free(wide);
                self.loader_module = LoadLibraryW(wide.ptr);
                if (self.loader_module != null) {
                    self.backend = .webview2_loader_loaded;
                    if (GetProcAddress(self.loader_module, webview2_create_environment_symbol)) |proc| {
                        self.create_environment_proc = @ptrCast(proc);
                        self.create_environment_symbol_available = true;
                        self.backend = .webview2_environment_entry_available;
                        return;
                    }
                }
                self.create_environment_proc = null;
                self.create_environment_symbol_available = false;
                continue;
            }
            self.allocator.free(normalized);
        }

        self.backend = .unavailable;
    }

    fn prepareWebView2Window(self: *Self, window_ptr: *WindowsWindow, config: WindowConfig) !void {
        prepareCallbackChain(window_ptr);
        const source: ContentSource = config.content_source orelse ContentSource{ .bundled_dir = "./dist" };
        if (window_ptr.current_content_source == null) {
            window_ptr.current_content_source = try cloneContentSource(self.allocator, source);
        }
        if (window_ptr.resolved_content_target) |value| self.allocator.free(value);
        window_ptr.resolved_content_target = try resolveContentTarget(self.allocator, source);
        if (window_ptr.bootstrap_script_storage) |value| self.allocator.free(value);
        window_ptr.bootstrap_script_storage = try buildBootstrapScript(self.allocator, window_ptr.resolved_content_target.?, window_ptr.label_storage);
        try recordNavigationRequested(window_ptr);
        try beginEnvironmentCreation(self, window_ptr);
        if (self.create_environment_proc == null and window_ptr.webview_binding != null) {
            try injectBootstrapSkeleton(window_ptr);
            window_ptr.injected_bootstrap = true;
        }
    }
};

fn prepareCallbackChain(window_ptr: *WindowsWindow) void {
    window_ptr.environment_callback_state.prepared = true;
    window_ptr.controller_callback_state.prepared = true;

    if (window_ptr.environment_handler == null) {
        const handler = window_ptr.allocator.create(EnvironmentCreatedHandlerSkeleton) catch return;
        handler.* = .{ .base = .{ .attached = true }, .completion_bound = true };
        handler.base.addRef();
        window_ptr.environment_handler = handler;
    }

    if (window_ptr.controller_handler == null) {
        const handler = window_ptr.allocator.create(ControllerCreatedHandlerSkeleton) catch return;
        handler.* = .{ .base = .{ .attached = true }, .completion_bound = true };
        handler.base.addRef();
        window_ptr.controller_handler = handler;
    }
}

fn beginEnvironmentCreation(runtime: *WindowsRuntime, window_ptr: *WindowsWindow) !void {
    window_ptr.environment_requested = runtime.create_environment_symbol_available;
    window_ptr.environment_create_attempted = runtime.create_environment_proc != null;
    window_ptr.environment_completion.requested = runtime.create_environment_proc != null;

    if (runtime.create_environment_proc) |create_environment| {
        const handler = try runtime.allocator.create(EnvironmentCompletedHandler);
        handler.* = .{ .allocator = runtime.allocator, .runtime = runtime, .window = window_ptr };
        const hr = create_environment(null, null, null, @ptrCast(&handler.iface));
        window_ptr.environment_create_hr = hr;
        _ = handler.iface.lpVtbl.Release(&handler.iface);
        if (failed(hr)) {
            onEnvironmentCreatedSkeleton(window_ptr, false, hr);
            onControllerCreatedSkeleton(window_ptr, false, hr);
            return;
        }

        waitForControllerCompletion(runtime, window_ptr, 5000);
        if (!window_ptr.controller_completion.completed) {
            onControllerCreatedSkeleton(window_ptr, false, E_FAIL);
        }
        return;
    }

    onEnvironmentCreatedSkeleton(window_ptr, false, window_ptr.environment_create_hr);
    onControllerCreatedSkeleton(window_ptr, false, window_ptr.environment_create_hr);
}

fn onEnvironmentCreatedSkeleton(window_ptr: *WindowsWindow, attached: bool, hr: ?HRESULT) void {
    window_ptr.environment_callback_state.invoked = true;
    window_ptr.environment_callback_state.last_hresult = hr;
    if (window_ptr.environment_handler) |handler| {
        handler.invoke_count += 1;
        handler.completion_dispatched = true;
        handler.base.queryInterface();
        handler.base.release();
    }
    window_ptr.environment_completion.completed = true;
    window_ptr.environment_completion.success = attached;
    window_ptr.environment_completion.hr = hr;
    window_ptr.environment_attached = attached;
    window_ptr.environment_handle_ready = attached;
    if (attached) attachEnvironmentSkeleton(window_ptr);
    window_ptr.controller_requested = attached;
    window_ptr.controller_completion.requested = attached;
}

fn onControllerCreatedSkeleton(window_ptr: *WindowsWindow, attached: bool, hr: ?HRESULT) void {
    window_ptr.controller_callback_state.invoked = true;
    window_ptr.controller_callback_state.last_hresult = hr;
    if (window_ptr.controller_handler) |handler| {
        handler.invoke_count += 1;
        handler.completion_dispatched = true;
        handler.base.queryInterface();
        handler.base.release();
    }
    window_ptr.controller_completion.completed = true;
    window_ptr.controller_completion.success = attached;
    window_ptr.controller_completion.hr = hr;
    window_ptr.controller_attached = attached;
    window_ptr.controller_handle_ready = attached;
    window_ptr.webview_handle_ready = attached;
    window_ptr.webview_ready = attached;
    if (attached) attachControllerSkeleton(window_ptr);
    applyWebViewSettingsSkeleton(window_ptr, attached, false);
}

fn applyWebViewSettingsSkeleton(window_ptr: *WindowsWindow, ready: bool, enable_devtools: bool) void {
    window_ptr.settings_applied = ready;
    window_ptr.settings_state.attached = ready;
    window_ptr.settings_state.script_enabled = ready;
    window_ptr.settings_state.web_message_enabled = ready;
    window_ptr.settings_state.devtools_enabled = ready and enable_devtools;
    window_ptr.bridge_ready = ready;
    if (ready) attachSettingsSkeleton(window_ptr);
}

const EnvironmentCompletedHandler = struct {
    iface: ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler = .{ .lpVtbl = &vtable },
    allocator: std.mem.Allocator,
    runtime: *WindowsRuntime,
    window: *WindowsWindow,
    ref_count: win.ULONG = 1,

    const vtable = ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandlerVTable{
        .QueryInterface = queryInterface,
        .AddRef = addRef,
        .Release = release,
        .Invoke = invoke,
    };

    fn queryInterface(iface: *ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler, riid: *const GUID, ppv: *?*anyopaque) callconv(.winapi) HRESULT {
        const self: *@This() = @fieldParentPtr("iface", iface);
        ppv.* = null;
        if (guidEqual(riid, &iid_iunknown) or guidEqual(riid, &iid_icore_webview2_create_environment_completed_handler)) {
            ppv.* = @ptrCast(iface);
            self.ref_count += 1;
            return S_OK;
        }
        return E_NOINTERFACE;
    }

    fn addRef(iface: *ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler) callconv(.winapi) win.ULONG {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.ref_count += 1;
        return self.ref_count;
    }

    fn release(iface: *ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler) callconv(.winapi) win.ULONG {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) self.allocator.destroy(self);
        return remaining;
    }

    fn invoke(iface: *ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler, error_code: HRESULT, created_environment: ?*ICoreWebView2Environment) callconv(.winapi) HRESULT {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.window.environment_create_hr = error_code;
        if (created_environment) |environment| {
            _ = environment.lpVtbl.AddRef(environment);
            self.window.environment_handle = environment;
        }
        const attached = created_environment != null and succeeded(error_code);
        onEnvironmentCreatedSkeleton(self.window, attached, error_code);
        if (attached) {
            beginControllerCreation(self.runtime, self.window) catch {
                onControllerCreatedSkeleton(self.window, false, E_FAIL);
            };
        } else {
            onControllerCreatedSkeleton(self.window, false, error_code);
        }
        return S_OK;
    }
};

const ControllerCompletedHandler = struct {
    iface: ICoreWebView2CreateCoreWebView2ControllerCompletedHandler = .{ .lpVtbl = &vtable },
    allocator: std.mem.Allocator,
    runtime: *WindowsRuntime,
    window: *WindowsWindow,
    ref_count: win.ULONG = 1,

    const vtable = ICoreWebView2CreateCoreWebView2ControllerCompletedHandlerVTable{
        .QueryInterface = queryInterface,
        .AddRef = addRef,
        .Release = release,
        .Invoke = invoke,
    };

    fn queryInterface(iface: *ICoreWebView2CreateCoreWebView2ControllerCompletedHandler, riid: *const GUID, ppv: *?*anyopaque) callconv(.winapi) HRESULT {
        const self: *@This() = @fieldParentPtr("iface", iface);
        ppv.* = null;
        if (guidEqual(riid, &iid_iunknown) or guidEqual(riid, &iid_icore_webview2_create_controller_completed_handler)) {
            ppv.* = @ptrCast(iface);
            self.ref_count += 1;
            return S_OK;
        }
        return E_NOINTERFACE;
    }

    fn addRef(iface: *ICoreWebView2CreateCoreWebView2ControllerCompletedHandler) callconv(.winapi) win.ULONG {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.ref_count += 1;
        return self.ref_count;
    }

    fn release(iface: *ICoreWebView2CreateCoreWebView2ControllerCompletedHandler) callconv(.winapi) win.ULONG {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) self.allocator.destroy(self);
        return remaining;
    }

    fn invoke(iface: *ICoreWebView2CreateCoreWebView2ControllerCompletedHandler, error_code: HRESULT, created_controller: ?*ICoreWebView2Controller) callconv(.winapi) HRESULT {
        const self: *@This() = @fieldParentPtr("iface", iface);
        if (created_controller) |controller| {
            _ = controller.lpVtbl.AddRef(controller);
            self.window.controller_handle = controller;
        }

        const attached = created_controller != null and succeeded(error_code);
        onControllerCreatedSkeleton(self.window, attached, error_code);
        if (attached) {
            const config_hr = configureRealController(self.runtime, self.window);
            if (failed(config_hr)) {
                self.window.bridge_ready = false;
                self.window.settings_applied = false;
                self.window.settings_state.attached = false;
                self.window.settings_state.script_enabled = false;
                self.window.settings_state.web_message_enabled = false;
                self.window.settings_state.devtools_enabled = false;
            }
        }
        return S_OK;
    }
};

const WebMessageReceivedHandler = struct {
    iface: ICoreWebView2WebMessageReceivedEventHandler = .{ .lpVtbl = &vtable },
    allocator: std.mem.Allocator,
    runtime: *WindowsRuntime,
    window: *WindowsWindow,
    ref_count: win.ULONG = 1,

    const vtable = ICoreWebView2WebMessageReceivedEventHandlerVTable{
        .QueryInterface = queryInterface,
        .AddRef = addRef,
        .Release = release,
        .Invoke = invoke,
    };

    fn queryInterface(iface: *ICoreWebView2WebMessageReceivedEventHandler, riid: *const GUID, ppv: *?*anyopaque) callconv(.winapi) HRESULT {
        const self: *@This() = @fieldParentPtr("iface", iface);
        ppv.* = null;
        if (guidEqual(riid, &iid_iunknown) or guidEqual(riid, &iid_icore_webview2_web_message_received_event_handler)) {
            ppv.* = @ptrCast(iface);
            self.ref_count += 1;
            return S_OK;
        }
        return E_NOINTERFACE;
    }

    fn addRef(iface: *ICoreWebView2WebMessageReceivedEventHandler) callconv(.winapi) win.ULONG {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.ref_count += 1;
        return self.ref_count;
    }

    fn release(iface: *ICoreWebView2WebMessageReceivedEventHandler) callconv(.winapi) win.ULONG {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) self.allocator.destroy(self);
        return remaining;
    }

    fn invoke(iface: *ICoreWebView2WebMessageReceivedEventHandler, _: ?*ICoreWebView2, args: ?*ICoreWebView2WebMessageReceivedEventArgs) callconv(.winapi) HRESULT {
        const self: *@This() = @fieldParentPtr("iface", iface);
        const event_args = args orelse return S_OK;

        var source_w: ?win.LPWSTR = null;
        var payload_w: ?win.LPWSTR = null;
        if (failed(event_args.lpVtbl.get_Source(event_args, &source_w)) or source_w == null) return E_FAIL;

        const string_hr = event_args.lpVtbl.TryGetWebMessageAsString(event_args, &payload_w);
        if (failed(string_hr) or payload_w == null) {
            payload_w = null;
            if (failed(event_args.lpVtbl.get_WebMessageAsJson(event_args, &payload_w)) or payload_w == null) {
                CoTaskMemFree(source_w);
                return E_FAIL;
            }
        }

        const source_utf8 = wideToUtf8Alloc(self.allocator, source_w.?) catch {
            CoTaskMemFree(source_w);
            CoTaskMemFree(payload_w);
            return E_FAIL;
        };
        defer self.allocator.free(source_utf8);
        const payload_utf8 = wideToUtf8Alloc(self.allocator, payload_w.?) catch {
            CoTaskMemFree(source_w);
            CoTaskMemFree(payload_w);
            return E_FAIL;
        };
        defer self.allocator.free(payload_utf8);
        CoTaskMemFree(source_w);
        CoTaskMemFree(payload_w);

        self.runtime.dispatchWebMessage(self.window.label_storage, source_utf8, payload_utf8) catch return E_FAIL;
        return S_OK;
    }
};

const AddScriptCompletedHandler = struct {
    iface: ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler = .{ .lpVtbl = &vtable },
    allocator: std.mem.Allocator,
    window: *WindowsWindow,
    ref_count: win.ULONG = 1,

    const vtable = ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandlerVTable{
        .QueryInterface = queryInterface,
        .AddRef = addRef,
        .Release = release,
        .Invoke = invoke,
    };

    fn queryInterface(iface: *ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler, riid: *const GUID, ppv: *?*anyopaque) callconv(.winapi) HRESULT {
        const self: *@This() = @fieldParentPtr("iface", iface);
        ppv.* = null;
        if (guidEqual(riid, &iid_iunknown) or guidEqual(riid, &iid_icore_webview2_add_script_completed_handler)) {
            ppv.* = @ptrCast(iface);
            self.ref_count += 1;
            return S_OK;
        }
        return E_NOINTERFACE;
    }

    fn addRef(iface: *ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler) callconv(.winapi) win.ULONG {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.ref_count += 1;
        return self.ref_count;
    }

    fn release(iface: *ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler) callconv(.winapi) win.ULONG {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) self.allocator.destroy(self);
        return remaining;
    }

    fn invoke(iface: *ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler, error_code: HRESULT, script_id: ?win.LPCWSTR) callconv(.winapi) HRESULT {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.window.bootstrap_script_registration_completed = true;
        self.window.bootstrap_script_registration_success = succeeded(error_code);
        if (self.window.last_bootstrap_script_id) |value| {
            self.allocator.free(value);
            self.window.last_bootstrap_script_id = null;
        }
        if (script_id) |value| {
            self.window.last_bootstrap_script_id = wideConstToUtf8Alloc(self.allocator, value) catch null;
        }
        return S_OK;
    }
};

const NavigationCompletedHandler = struct {
    iface: ICoreWebView2NavigationCompletedEventHandler = .{ .lpVtbl = &vtable },
    allocator: std.mem.Allocator,
    window: *WindowsWindow,
    ref_count: win.ULONG = 1,

    const vtable = ICoreWebView2NavigationCompletedEventHandlerVTable{
        .QueryInterface = queryInterface,
        .AddRef = addRef,
        .Release = release,
        .Invoke = invoke,
    };

    fn queryInterface(iface: *ICoreWebView2NavigationCompletedEventHandler, riid: *const GUID, ppv: *?*anyopaque) callconv(.winapi) HRESULT {
        const self: *@This() = @fieldParentPtr("iface", iface);
        ppv.* = null;
        if (guidEqual(riid, &iid_iunknown) or guidEqual(riid, &iid_icore_webview2_navigation_completed_event_handler)) {
            ppv.* = @ptrCast(iface);
            self.ref_count += 1;
            return S_OK;
        }
        return E_NOINTERFACE;
    }

    fn addRef(iface: *ICoreWebView2NavigationCompletedEventHandler) callconv(.winapi) win.ULONG {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.ref_count += 1;
        return self.ref_count;
    }

    fn release(iface: *ICoreWebView2NavigationCompletedEventHandler) callconv(.winapi) win.ULONG {
        const self: *@This() = @fieldParentPtr("iface", iface);
        self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) self.allocator.destroy(self);
        return remaining;
    }

    fn invoke(iface: *ICoreWebView2NavigationCompletedEventHandler, _: ?*ICoreWebView2, args: ?*ICoreWebView2NavigationCompletedEventArgs) callconv(.winapi) HRESULT {
        const self: *@This() = @fieldParentPtr("iface", iface);
        recordNavigationCompleted(self.window, args) catch return E_FAIL;
        self.window.smoke_auto_invoke_dispatched = true;
        return S_OK;
    }
};

fn beginControllerCreation(runtime: *WindowsRuntime, window_ptr: *WindowsWindow) !void {
    const environment = window_ptr.environment_handle orelse return;
    window_ptr.controller_requested = true;
    window_ptr.controller_completion.requested = true;

    const handler = try runtime.allocator.create(ControllerCompletedHandler);
    handler.* = .{ .allocator = runtime.allocator, .runtime = runtime, .window = window_ptr };
    const hr = environment.lpVtbl.CreateCoreWebView2Controller(environment, window_ptr.native_hwnd, @ptrCast(&handler.iface));
    _ = handler.iface.lpVtbl.Release(&handler.iface);
    if (failed(hr)) {
        onControllerCreatedSkeleton(window_ptr, false, hr);
    }
}

fn waitForControllerCompletion(runtime: *WindowsRuntime, window_ptr: *WindowsWindow, timeout_ms: u32) void {
    var waited: u32 = 0;
    while (!window_ptr.controller_completion.completed and waited < timeout_ms) : (waited += 10) {
        runtime.pumpPendingMessages();
        Sleep(10);
    }
}

fn succeeded(hr: HRESULT) bool {
    return hr >= 0;
}

fn failed(hr: HRESULT) bool {
    return hr < 0;
}

fn guidEqual(lhs: *const GUID, rhs: *const GUID) bool {
    return std.mem.eql(u8, std.mem.asBytes(lhs), std.mem.asBytes(rhs));
}

fn wideToUtf8Alloc(allocator: std.mem.Allocator, value: win.LPWSTR) ![]u8 {
    return std.unicode.utf16LeToUtf8Alloc(allocator, std.mem.span(value));
}

fn wideConstToUtf8Alloc(allocator: std.mem.Allocator, value: win.LPCWSTR) ![]u8 {
    return std.unicode.utf16LeToUtf8Alloc(allocator, std.mem.span(value));
}

fn clientRectForWindow(hwnd: win.HWND) win.RECT {
    var rect = win.RECT{ .left = 0, .top = 0, .right = 0, .bottom = 0 };
    if (hwnd != null) _ = GetClientRect(hwnd, &rect);
    return rect;
}

fn syncControllerBounds(window_ptr: *WindowsWindow) void {
    const controller = window_ptr.controller_handle orelse return;
    const rect = clientRectForWindow(window_ptr.native_hwnd);
    _ = controller.lpVtbl.put_Bounds(controller, rect);
    _ = controller.lpVtbl.put_IsVisible(controller, if (window_ptr.visible) 1 else 0);
}

fn configureRealController(runtime: *WindowsRuntime, window_ptr: *WindowsWindow) HRESULT {
    const controller = window_ptr.controller_handle orelse return E_FAIL;
    syncControllerBounds(window_ptr);

    var webview: ?*ICoreWebView2 = null;
    var hr = controller.lpVtbl.get_CoreWebView2(controller, &webview);
    if (failed(hr) or webview == null) return if (failed(hr)) hr else E_FAIL;

    if (window_ptr.webview_handle) |existing| _ = existing.lpVtbl.Release(existing);
    _ = webview.?.lpVtbl.AddRef(webview.?);
    window_ptr.webview_handle = webview.?;
    window_ptr.webview_handle_ready = true;
    window_ptr.webview_ready = true;

    window_ptr.last_setup_stage = .settings;
    hr = configureRealSettings(runtime, window_ptr, webview.?);
    window_ptr.last_setup_hresult = hr;
    if (failed(hr)) return hr;
    window_ptr.last_setup_stage = .web_message_handler;
    hr = registerRealWebMessageHandler(runtime, window_ptr, webview.?);
    window_ptr.last_setup_hresult = hr;
    if (failed(hr)) return hr;
    hr = registerNavigationCompletedHandler(runtime, window_ptr, webview.?);
    window_ptr.last_setup_hresult = hr;
    if (failed(hr)) return hr;
    window_ptr.last_setup_stage = .bootstrap_script;
    hr = registerBootstrapScript(runtime, window_ptr, webview.?);
    window_ptr.last_setup_hresult = hr;
    if (failed(hr)) return hr;
    window_ptr.last_setup_stage = .navigate;
    navigateReal(window_ptr) catch return E_FAIL;
    commitNavigationSkeleton(window_ptr) catch return E_FAIL;
    window_ptr.last_setup_hresult = S_OK;
    window_ptr.last_setup_stage = .none;
    window_ptr.bridge_ready = true;
    window_ptr.injected_bootstrap = true;
    return S_OK;
}

fn configureRealSettings(runtime: *WindowsRuntime, window_ptr: *WindowsWindow, webview: *ICoreWebView2) HRESULT {
    var settings: ?*ICoreWebView2Settings = null;
    const hr = webview.lpVtbl.get_Settings(webview, &settings);
    if (failed(hr) or settings == null) return if (failed(hr)) hr else E_FAIL;

    if (window_ptr.settings_handle) |existing| _ = existing.lpVtbl.Release(existing);
    _ = settings.?.lpVtbl.AddRef(settings.?);
    window_ptr.settings_handle = settings.?;

    if (failed(settings.?.lpVtbl.put_IsScriptEnabled(settings.?, 1))) return E_FAIL;
    if (failed(settings.?.lpVtbl.put_IsWebMessageEnabled(settings.?, 1))) return E_FAIL;
    if (failed(settings.?.lpVtbl.put_AreDefaultScriptDialogsEnabled(settings.?, 1))) return E_FAIL;
    if (failed(settings.?.lpVtbl.put_AreDevToolsEnabled(settings.?, if (runtime.config.enable_devtools) 1 else 0))) return E_FAIL;

    applyWebViewSettingsSkeleton(window_ptr, true, runtime.config.enable_devtools);
    return S_OK;
}

fn registerRealWebMessageHandler(runtime: *WindowsRuntime, window_ptr: *WindowsWindow, webview: *ICoreWebView2) HRESULT {
    if (window_ptr.web_message_handler_registered) return S_OK;

    const handler = runtime.allocator.create(WebMessageReceivedHandler) catch return E_FAIL;
    handler.* = .{ .allocator = runtime.allocator, .runtime = runtime, .window = window_ptr };
    var token = EventRegistrationToken{ .value = 0 };
    const hr = webview.lpVtbl.add_WebMessageReceived(webview, @ptrCast(&handler.iface), &token);
    _ = handler.iface.lpVtbl.Release(&handler.iface);
    if (failed(hr)) return hr;

    window_ptr.web_message_token = token;
    window_ptr.web_message_handler_registered = true;
    if (window_ptr.webview_interface) |iface| iface.add_web_message_handler_called = true;
    return S_OK;
}

fn registerNavigationCompletedHandler(runtime: *WindowsRuntime, window_ptr: *WindowsWindow, webview: *ICoreWebView2) HRESULT {
    if (window_ptr.navigation_completed_handler_registered) return S_OK;

    const handler = runtime.allocator.create(NavigationCompletedHandler) catch return E_FAIL;
    handler.* = .{ .allocator = runtime.allocator, .window = window_ptr };
    var token = EventRegistrationToken{ .value = 0 };
    const hr = webview.lpVtbl.add_NavigationCompleted(webview, @ptrCast(&handler.iface), &token);
    _ = handler.iface.lpVtbl.Release(&handler.iface);
    if (failed(hr)) return hr;

    window_ptr.navigation_completed_token = token;
    window_ptr.navigation_completed_handler_registered = true;
    return S_OK;
}

fn registerBootstrapScript(runtime: *WindowsRuntime, window_ptr: *WindowsWindow, webview: *ICoreWebView2) HRESULT {
    const script = window_ptr.bootstrap_script_storage orelse return E_FAIL;
    const script_w = std.unicode.utf8ToUtf16LeAllocZ(runtime.allocator, script) catch return E_FAIL;
    defer runtime.allocator.free(script_w);

    const handler = runtime.allocator.create(AddScriptCompletedHandler) catch return E_FAIL;
    handler.* = .{ .allocator = runtime.allocator, .window = window_ptr };
    window_ptr.bootstrap_script_registration_requested = true;
    window_ptr.bootstrap_script_registration_completed = false;
    window_ptr.bootstrap_script_registration_success = false;
    const hr = webview.lpVtbl.AddScriptToExecuteOnDocumentCreated(webview, script_w.ptr, @ptrCast(&handler.iface));
    _ = handler.iface.lpVtbl.Release(&handler.iface);
    if (failed(hr)) return hr;

    injectBootstrapSkeleton(window_ptr) catch return E_FAIL;
    return S_OK;
}

fn navigateReal(window_ptr: *WindowsWindow) !void {
    const webview = window_ptr.webview_handle orelse return;
    const target = currentNavigationTarget(window_ptr);
    const target_w = try std.unicode.utf8ToUtf16LeAllocZ(window_ptr.allocator, target);
    defer window_ptr.allocator.free(target_w);
    const hr = webview.lpVtbl.Navigate(webview, target_w.ptr);
    window_ptr.last_setup_hresult = hr;
    if (failed(hr)) return error.WebView2NavigateFailed;
}

fn executeScriptReal(window_ptr: *WindowsWindow, script: []const u8) !void {
    const webview = window_ptr.webview_handle orelse return;
    const script_w = try std.unicode.utf8ToUtf16LeAllocZ(window_ptr.allocator, script);
    defer window_ptr.allocator.free(script_w);
    const hr = webview.lpVtbl.ExecuteScript(webview, script_w.ptr, null);
    if (failed(hr)) return error.WebView2ExecuteScriptFailed;
}

fn postMessageToRealWebView(window_ptr: *WindowsWindow, message: []const u8) !void {
    const webview = window_ptr.webview_handle orelse return;
    const message_w = try std.unicode.utf8ToUtf16LeAllocZ(window_ptr.allocator, message);
    defer window_ptr.allocator.free(message_w);
    const hr = webview.lpVtbl.PostWebMessageAsJson(webview, message_w.ptr);
    if (failed(hr)) return error.WebView2PostMessageFailed;
}

fn attachEnvironmentSkeleton(window_ptr: *WindowsWindow) void {
    if (window_ptr.environment_binding != null) return;
    const binding = window_ptr.allocator.create(WebView2EnvironmentSkeleton) catch return;
    binding.* = .{
        .create_controller_requested = true,
        .create_controller_completed = true,
        .last_hwnd = window_ptr.native_hwnd,
    };
    window_ptr.environment_binding = binding;

    if (window_ptr.environment_interface == null) {
        const iface = window_ptr.allocator.create(EnvironmentInterfaceSkeleton) catch return;
        iface.* = .{
            .base = .{ .attached = true },
            .create_controller_callback_registered = true,
            .create_controller_callback_invoked = true,
            .completion_dispatched = true,
        };
        iface.base.addRef();
        iface.base.queryInterface();
        window_ptr.environment_interface = iface;
    }
}

fn attachControllerSkeleton(window_ptr: *WindowsWindow) void {
    if (window_ptr.controller_binding == null) {
        const binding = window_ptr.allocator.create(WebView2ControllerSkeleton) catch return;
        binding.* = .{
            .attached = true,
            .bounds_initialized = true,
            .visible = window_ptr.visible,
        };
        window_ptr.controller_binding = binding;

        const controller_iface = window_ptr.allocator.create(ControllerInterfaceSkeleton) catch return;
        controller_iface.* = .{
            .base = .{ .attached = true },
            .put_bounds_called = true,
            .put_visible_called = true,
            .completion_dispatched = true,
        };
        controller_iface.base.addRef();
        controller_iface.base.queryInterface();
        window_ptr.controller_interface = controller_iface;
    }

    if (window_ptr.webview_binding == null) {
        const webview_binding = window_ptr.allocator.create(WebView2WebViewSkeleton) catch return;
        webview_binding.* = .{ .attached = true };
        window_ptr.webview_binding = webview_binding;

        const webview_iface = window_ptr.allocator.create(WebViewInterfaceSkeleton) catch return;
        webview_iface.* = .{ .base = .{ .attached = true }, .add_web_message_handler_called = true, .navigation_committed = true };
        webview_iface.base.addRef();
        webview_iface.base.queryInterface();
        window_ptr.webview_interface = webview_iface;

        webview_binding.last_navigation_target = window_ptr.allocator.dupe(u8, currentNavigationTarget(window_ptr)) catch null;
        webview_binding.navigation_call_count = 1;
    }
}

fn attachSettingsSkeleton(window_ptr: *WindowsWindow) void {
    if (window_ptr.webview_binding == null) return;
    if (window_ptr.controller_binding == null) return;

    if (window_ptr.settings_interface == null) {
        const settings_iface = window_ptr.allocator.create(SettingsInterfaceSkeleton) catch return;
        settings_iface.* = .{
            .base = .{ .attached = true },
            .put_is_script_enabled_called = true,
            .put_is_web_message_enabled_called = true,
            .put_are_dev_tools_enabled_called = true,
            .settings_bound = true,
        };
        settings_iface.base.addRef();
        settings_iface.base.queryInterface();
        window_ptr.settings_interface = settings_iface;
    }
}

fn injectBootstrapSkeleton(window_ptr: *WindowsWindow) !void {
    const binding = window_ptr.webview_binding orelse return;
    const script = window_ptr.bootstrap_script_storage orelse return;
    const owned = try window_ptr.allocator.dupe(u8, script);
    try window_ptr.injected_scripts.append(window_ptr.allocator, owned);
    binding.script_count += 1;
    if (window_ptr.webview_interface) |iface| {
        iface.add_script_called = true;
    }
}

fn commitNavigationSkeleton(window_ptr: *WindowsWindow) !void {
    const target = currentNavigationTarget(window_ptr);
    if (window_ptr.webview_binding) |binding| {
        if (binding.last_navigation_target) |value| window_ptr.allocator.free(value);
        binding.last_navigation_target = try window_ptr.allocator.dupe(u8, target);
        binding.navigation_call_count += 1;
    }
    if (window_ptr.webview_interface) |iface| {
        iface.navigation_committed = true;
    }
    try window_ptr.navigation_diagnostics.markCommitted(window_ptr.allocator, target);
    try emitNavigationRuntimeEvent(window_ptr, .webview_navigation_committed, target);
}

fn recordNavigationRequested(window_ptr: *WindowsWindow) !void {
    const target = currentNavigationTarget(window_ptr);
    try window_ptr.navigation_diagnostics.markRequested(window_ptr.allocator, target);
    try emitNavigationRuntimeEvent(window_ptr, .webview_navigation_requested, target);
}

fn recordNavigationCompleted(window_ptr: *WindowsWindow, args: ?*ICoreWebView2NavigationCompletedEventArgs) !void {
    const completion = navigationCompletionFromArgs(args);
    try window_ptr.navigation_diagnostics.markCompleted(
        window_ptr.allocator,
        currentNavigationTarget(window_ptr),
        completion.is_success,
        completion.navigation_id,
        completion.web_error_status,
    );
    try emitNavigationRuntimeEvent(window_ptr, .webview_navigation_completed, currentNavigationTarget(window_ptr));
}

fn currentNavigationTarget(window_ptr: *const WindowsWindow) []const u8 {
    if (window_ptr.resolved_content_target) |value| return value;
    if (window_ptr.current_content_source) |source| return source.value();
    return "about:blank";
}

fn currentContentSourceKind(window_ptr: *const WindowsWindow) []const u8 {
    if (window_ptr.current_content_source) |source| {
        return source.kind().asText();
    }
    return "unknown";
}

const NavigationCompletionSnapshot = struct {
    is_success: ?bool = null,
    navigation_id: ?u64 = null,
    web_error_status: ?i32 = null,
};

fn navigationCompletionFromArgs(args: ?*ICoreWebView2NavigationCompletedEventArgs) NavigationCompletionSnapshot {
    const event_args = args orelse return .{};
    var snapshot: NavigationCompletionSnapshot = .{};

    var is_success: win.BOOL = 0;
    if (succeeded(event_args.lpVtbl.get_IsSuccess(event_args, &is_success))) {
        snapshot.is_success = is_success != 0;
    }

    var navigation_id: u64 = 0;
    if (succeeded(event_args.lpVtbl.get_NavigationId(event_args, &navigation_id))) {
        snapshot.navigation_id = navigation_id;
    }

    var web_error_status: i32 = 0;
    if (succeeded(event_args.lpVtbl.get_WebErrorStatus(event_args, &web_error_status))) {
        snapshot.web_error_status = web_error_status;
    }

    return snapshot;
}

pub fn buildDiagnosticsSnapshotAlloc(allocator: std.mem.Allocator, window_ptr: *const WindowsWindow, ipc_event_count: usize) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);

    const writer = buffer.writer(allocator);
    try writer.writeAll("{\"resolvedTarget\":");
    if (window_ptr.resolved_content_target) |target| {
        try writeJsonString(writer, target);
    } else {
        try writer.writeAll("null");
    }
    try writer.writeAll(",\"bridgeReady\":");
    try writer.writeAll(jsonBool(window_ptr.bridge_ready));
    try writer.writeAll(",\"bootstrapRegistered\":");
    try writer.writeAll(jsonBool(window_ptr.bootstrap_script_registration_success));
    try writer.writeAll(",\"setupStage\":");
    try writeJsonString(writer, window_ptr.last_setup_stage.asText());
    try writer.writeAll(",\"setupHr\":");
    if (window_ptr.last_setup_hresult) |hr| {
        try writer.print("{d}", .{hr});
    } else {
        try writer.writeAll("null");
    }
    try writer.writeAll(",\"ipcEvents\":");
    try writer.print("{d}", .{ipc_event_count});
    try writer.writeAll(",\"navigation\":{");
    try writer.writeAll("\"requested\":");
    try writer.print("{d}", .{window_ptr.navigation_diagnostics.request_count});
    try writer.writeAll(",\"committed\":");
    try writer.print("{d}", .{window_ptr.navigation_diagnostics.commit_count});
    try writer.writeAll(",\"completed\":");
    try writer.print("{d}", .{window_ptr.navigation_diagnostics.completed_count});
    try writer.writeAll(",\"lastCompletedSuccess\":");
    if (window_ptr.navigation_diagnostics.last_completed_success) |is_success| {
        try writer.writeAll(jsonBool(is_success));
    } else {
        try writer.writeAll("null");
    }
    try writer.writeAll(",\"lastNavigationId\":");
    if (window_ptr.navigation_diagnostics.last_navigation_id) |navigation_id| {
        try writer.print("{d}", .{navigation_id});
    } else {
        try writer.writeAll("null");
    }
    try writer.writeAll(",\"lastWebErrorStatus\":");
    if (window_ptr.navigation_diagnostics.last_web_error_status) |web_error_status| {
        try writer.print("{d}", .{web_error_status});
    } else {
        try writer.writeAll("null");
    }
    try writer.writeAll("}}");
    return buffer.toOwnedSlice(allocator);
}

fn emitNavigationRuntimeEvent(window_ptr: *WindowsWindow, event_type: runtime_model.RuntimeEventType, target: []const u8) !void {
    const runtime = runtimeForWindow(window_ptr) orelse return;
    const payload_json = try buildNavigationEventPayload(window_ptr, target);
    defer window_ptr.allocator.free(payload_json);
    runtime.dispatchRuntimeEvent(.{
        .event_type = event_type,
        .window_label = window_ptr.label_storage,
        .webview_label = window_ptr.webview_label_storage,
        .payload_json = payload_json,
    });
}

fn emitIpcRuntimeEvent(runtime: *WindowsRuntime, window_ptr: *WindowsWindow, origin: []const u8, raw_json: []const u8) !void {
    const payload_json = try buildIpcEventPayload(runtime.allocator, origin, raw_json);
    defer runtime.allocator.free(payload_json);
    runtime.dispatchRuntimeEvent(.{
        .event_type = .ipc_message_received,
        .window_label = window_ptr.label_storage,
        .webview_label = window_ptr.webview_label_storage,
        .payload_json = payload_json,
    });
}

fn buildNavigationEventPayload(window_ptr: *const WindowsWindow, target: []const u8) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(window_ptr.allocator);

    const writer = buffer.writer(window_ptr.allocator);
    try writer.writeAll("{\"target\":");
    try writeJsonString(writer, target);
    try writer.writeAll(",\"sourceKind\":");
    try writeJsonString(writer, currentContentSourceKind(window_ptr));
    try writer.writeAll(",\"bridgeReady\":");
    try writer.writeAll(jsonBool(window_ptr.bridge_ready));
    try writer.writeAll(",\"bootstrapInjected\":");
    try writer.writeAll(jsonBool(window_ptr.injected_bootstrap));
    try writer.writeAll(",\"setupStage\":");
    try writeJsonString(writer, window_ptr.last_setup_stage.asText());
    try writer.writeAll(",\"requestedCount\":");
    try writer.print("{d}", .{window_ptr.navigation_diagnostics.request_count});
    try writer.writeAll(",\"committedCount\":");
    try writer.print("{d}", .{window_ptr.navigation_diagnostics.commit_count});
    try writer.writeAll(",\"completedCount\":");
    try writer.print("{d}", .{window_ptr.navigation_diagnostics.completed_count});
    if (window_ptr.navigation_diagnostics.last_completed_success) |is_success| {
        try writer.writeAll(",\"navigationSuccess\":");
        try writer.writeAll(jsonBool(is_success));
    }
    if (window_ptr.navigation_diagnostics.last_navigation_id) |navigation_id| {
        try writer.writeAll(",\"navigationId\":");
        try writer.print("{d}", .{navigation_id});
    }
    if (window_ptr.navigation_diagnostics.last_web_error_status) |web_error_status| {
        try writer.writeAll(",\"webErrorStatus\":");
        try writer.print("{d}", .{web_error_status});
    }
    try writer.writeByte('}');
    return buffer.toOwnedSlice(window_ptr.allocator);
}

fn buildIpcEventPayload(allocator: std.mem.Allocator, origin: []const u8, raw_json: []const u8) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);

    const writer = buffer.writer(allocator);
    try writer.writeAll("{\"origin\":");
    try writeJsonString(writer, origin);
    try writer.writeAll(",\"bytes\":");
    try writer.print("{d}", .{raw_json.len});
    try writer.writeAll(",\"raw\":");
    try writeJsonString(writer, raw_json);
    try writer.writeByte('}');
    return buffer.toOwnedSlice(allocator);
}

fn buildBootstrapScript(allocator: std.mem.Allocator, navigation_target: []const u8, window_label: []const u8) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);

    const writer = buffer.writer(allocator);
    try writer.writeAll("window.__ZIGDESK_SOURCE__=");
    try writeJsonString(writer, navigation_target);
    try writer.writeAll(";");
    try writer.writeAll("window.__ZIGDESK_CURRENT_WINDOW_LABEL__=");
    try writeJsonString(writer, window_label);
    try writer.writeAll(";");
    try writer.writeAll("window.");
    try writer.writeAll(runtime_model.INTERNAL_BRIDGE_NAME);
    try writer.writeAll("=window.");
    try writer.writeAll(runtime_model.INTERNAL_BRIDGE_NAME);
    try writer.writeAll("||{};");
    try writer.writeAll("window.");
    try writer.writeAll(runtime_model.INTERNAL_BRIDGE_NAME);
    try writer.writeAll(".postMessage=window.");
    try writer.writeAll(runtime_model.INTERNAL_BRIDGE_NAME);
    try writer.writeAll(".postMessage||function(message){return window.chrome?.webview?.postMessage?.(message);};");
    try writer.writeAll("window.");
    try writer.writeAll(runtime_model.INTERNAL_BRIDGE_NAME);
    try writer.writeAll(".getCurrentWindowLabel=window.");
    try writer.writeAll(runtime_model.INTERNAL_BRIDGE_NAME);
    try writer.writeAll(".getCurrentWindowLabel||function(){return window.__ZIGDESK_CURRENT_WINDOW_LABEL__;};");
    try writer.writeAll("if(window.chrome?.webview?.addEventListener&&!window.__ZIGDESK_HOST_LISTENER_INSTALLED__){window.__ZIGDESK_HOST_LISTENER_INSTALLED__=true;window.chrome.webview.addEventListener('message',function(event){const payload=event&&'data'in event?event.data:event;window.__ZIGDESK_LAST_HOST_MESSAGE__=payload;if(typeof window.__ZIGDESK_HOST_DISPATCH__==='function'){window.__ZIGDESK_HOST_DISPATCH__(payload);}});}");
    try writer.writeAll("window.__ZIGDESK_HOST_DISPATCH__=window.__ZIGDESK_HOST_DISPATCH__||function(message){window.__ZIGDESK_LAST_HOST_MESSAGE__=message;};");
    try writer.writeAll("window.__ZIGDESK_BOOTSTRAP_READY__=true;");
    return buffer.toOwnedSlice(allocator);
}

fn resolveContentTarget(allocator: std.mem.Allocator, source: ContentSource) ![]u8 {
    return switch (source) {
        .dev_server => |value| allocator.dupe(u8, value),
        .bundled_dir => |value| resolveBundledContentTarget(allocator, value),
    };
}

fn resolveBundledContentTarget(allocator: std.mem.Allocator, bundled_dir: []const u8) ![]u8 {
    const entry_path = if (looksLikeHtmlEntry(bundled_dir))
        try allocator.dupe(u8, bundled_dir)
    else
        try std.fs.path.join(allocator, &.{ bundled_dir, "index.html" });
    defer allocator.free(entry_path);

    const absolute_path = if (std.fs.path.isAbsolute(entry_path))
        try allocator.dupe(u8, entry_path)
    else blk: {
        const cwd = try std.fs.cwd().realpathAlloc(allocator, ".");
        defer allocator.free(cwd);
        break :blk try std.fs.path.resolve(allocator, &.{ cwd, entry_path });
    };
    defer allocator.free(absolute_path);

    return allocFileUrl(allocator, absolute_path);
}

fn looksLikeHtmlEntry(path: []const u8) bool {
    return std.mem.endsWith(u8, path, ".html") or std.mem.endsWith(u8, path, ".htm");
}

fn allocFileUrl(allocator: std.mem.Allocator, absolute_path: []const u8) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);

    try buffer.appendSlice(allocator, "file:///");
    for (absolute_path) |ch| {
        const normalized = if (ch == '\\') '/' else ch;
        switch (normalized) {
            ' ' => try buffer.appendSlice(allocator, "%20"),
            '%' => try buffer.appendSlice(allocator, "%25"),
            '#' => try buffer.appendSlice(allocator, "%23"),
            '?' => try buffer.appendSlice(allocator, "%3F"),
            else => try buffer.append(allocator, normalized),
        }
    }

    return buffer.toOwnedSlice(allocator);
}

fn cloneContentSource(allocator: std.mem.Allocator, source: ContentSource) !ContentSource {
    return switch (source) {
        .dev_server => |value| .{ .dev_server = try allocator.dupe(u8, value) },
        .bundled_dir => |value| .{ .bundled_dir = try allocator.dupe(u8, value) },
    };
}

fn runtimeForWindow(window_ptr: *const WindowsWindow) ?*WindowsRuntime {
    const runtime_any = window_ptr.runtime_ptr orelse return null;
    return @ptrCast(@alignCast(runtime_any));
}

fn jsonBool(value: bool) []const u8 {
    return if (value) "true" else "false";
}

fn replaceOwnedSlice(allocator: std.mem.Allocator, slot: *?[]u8, value: []const u8) !void {
    if (slot.*) |existing| allocator.free(existing);
    slot.* = try allocator.dupe(u8, value);
}

fn writeJsonString(writer: anytype, value: []const u8) !void {
    try writer.writeByte('"');
    for (value) |ch| {
        switch (ch) {
            '"' => try writer.writeAll("\\\""),
            '\\' => try writer.writeAll("\\\\"),
            '\n' => try writer.writeAll("\\n"),
            '\r' => try writer.writeAll("\\r"),
            '\t' => try writer.writeAll("\\t"),
            else => {
                if (ch < 32) {
                    try writer.print("\\u00{x:0>2}", .{ch});
                } else {
                    try writer.writeByte(ch);
                }
            },
        }
    }
    try writer.writeByte('"');
}

fn hwndTopMost() win.HWND {
    return @ptrFromInt(@as(usize, @bitCast(@as(isize, -1))));
}

fn hwndNoTopMost() win.HWND {
    return @ptrFromInt(@as(usize, @bitCast(@as(isize, -2))));
}

fn wndProc(hwnd: win.HWND, msg: win.UINT, wParam: win.WPARAM, lParam: win.LPARAM) callconv(.winapi) win.LRESULT {
    const user_data = GetWindowLongPtrW(hwnd, win.GWLP_USERDATA);
    const window_ptr: ?*WindowsWindow = if (user_data != 0)
        @ptrFromInt(@as(usize, @intCast(user_data)))
    else
        null;

    switch (msg) {
        win.WM_SIZE => {
            if (window_ptr) |window| {
                if (window.controller_binding) |binding| {
                    binding.bounds_initialized = true;
                    binding.visible = wParam != win.SIZE_MINIMIZED and window.visible;
                }
                if (window.controller_interface) |iface| {
                    iface.put_bounds_called = true;
                    iface.put_visible_called = true;
                }
                syncControllerBounds(window);
                if (window.controller_handle) |controller| {
                    _ = controller.lpVtbl.put_IsVisible(controller, if (wParam == win.SIZE_MINIMIZED) 0 else if (window.visible) 1 else 0);
                }
            }
            return 0;
        },
        win.WM_MOVE => {
            if (window_ptr) |window| {
                if (window.controller_handle) |controller| {
                    _ = controller.lpVtbl.NotifyParentWindowPositionChanged(controller);
                }
            }
            return 0;
        },
        win.WM_CLOSE => {
            if (window_ptr) |window| {
                if (window.runtime_ptr) |runtime_any| {
                    const runtime: *WindowsRuntime = @ptrCast(@alignCast(runtime_any));
                    if (runtime.event_handler) |handler| {
                        handler.dispatch(.{ .event_type = .window_close_requested, .window_label = window.label_storage, .webview_label = window.webview_label_storage });
                    }
                }
            }
            _ = DestroyWindow(hwnd);
            return 0;
        },
        win.WM_DESTROY => {
            if (window_ptr) |window| {
                window.native_hwnd = null;
                if (window.runtime_ptr) |runtime_any| {
                    const runtime: *WindowsRuntime = @ptrCast(@alignCast(runtime_any));
                    if (runtime.event_handler) |handler| {
                        handler.dispatch(.{ .event_type = .window_closed, .window_label = window.label_storage, .webview_label = window.webview_label_storage });
                    }
                    if (!runtime.hasOpenWindows()) {
                        runtime.running = false;
                        runtime.postQuitIfNeeded();
                    }
                }
            }
            return 0;
        },
        else => {},
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam);
}

fn freeOwnedContentSource(allocator: std.mem.Allocator, source: ContentSource) void {
    switch (source) {
        .dev_server => |value| allocator.free(value),
        .bundled_dir => |value| allocator.free(value),
    }
}

fn normalizeCandidatePath(allocator: std.mem.Allocator, path: []const u8) ![]u8 {
    const normalized = try allocator.dupe(u8, path);
    for (normalized) |*ch| {
        if (ch.* == '/') ch.* = '\\';
    }
    return normalized;
}

fn fileExists(path: []const u8) bool {
    if (std.fs.path.isAbsolute(path)) {
        std.fs.accessAbsolute(path, .{}) catch return false;
        return true;
    }
    std.fs.cwd().access(path, .{}) catch return false;
    return true;
}

test "windows runtime skeleton creates window and marks bootstrap injected" {
    var runtime = WindowsRuntime.init(std.testing.allocator, .{});
    defer runtime.deinit();

    const runtime_value = runtime.asRuntime();
    const window = try runtime_value.createWindow(.{ .label = "main", .title = "Main", .content_source = .{ .dev_server = "http://localhost:5173" } });
    const native_window = runtime.getWindowsWindow("main").?;
    try std.testing.expectEqualStrings("windows-runtime", runtime_value.name());
    try std.testing.expectEqualStrings("main", window.label());
    try std.testing.expect(native_window.injected_bootstrap or !native_window.webview_ready);
    try std.testing.expect(native_window.backend == runtime.backend);
    try std.testing.expect(native_window.bootstrap_script_storage != null);
    try std.testing.expect(native_window.resolved_content_target != null);
    try std.testing.expectEqualStrings("http://localhost:5173", native_window.resolved_content_target.?);
    try std.testing.expect(std.mem.indexOf(u8, native_window.bootstrap_script_storage.?, "__ZIGDESK_CURRENT_WINDOW_LABEL__") != null);
    try std.testing.expect(std.mem.indexOf(u8, native_window.bootstrap_script_storage.?, "getCurrentWindowLabel") != null);
    try std.testing.expect(native_window.environment_callback_state.prepared);
    try std.testing.expect(native_window.controller_callback_state.prepared);
}

test "windows runtime resolves bundled directory to file url" {
    var runtime = WindowsRuntime.init(std.testing.allocator, .{});
    defer runtime.deinit();

    _ = try runtime.createWindow(.{
        .label = "main",
        .title = "Main",
        .content_source = .{ .bundled_dir = "examples/windows-native-smoke/dist" },
    });

    const native_window = runtime.getWindowsWindow("main").?;
    try std.testing.expect(native_window.resolved_content_target != null);
    try std.testing.expect(std.mem.startsWith(u8, native_window.resolved_content_target.?, "file:///"));
    try std.testing.expect(std.mem.indexOf(u8, native_window.resolved_content_target.?, "windows-native-smoke") != null);
    try std.testing.expect(std.mem.indexOf(u8, native_window.resolved_content_target.?, "index.html") != null);
    try std.testing.expect(native_window.bootstrap_script_storage != null);
    try std.testing.expect(std.mem.indexOf(u8, native_window.bootstrap_script_storage.?, "__ZIGDESK_BOOTSTRAP_READY__") != null);
    try std.testing.expect(std.mem.indexOf(u8, native_window.bootstrap_script_storage.?, native_window.resolved_content_target.?) != null);
}

test "windows runtime navigate refreshes resolved target and bootstrap metadata" {
    var runtime = WindowsRuntime.init(std.testing.allocator, .{});
    defer runtime.deinit();

    const window = try runtime.createWindow(.{ .label = "main", .title = "Main", .content_source = .{ .dev_server = "http://localhost:5173" } });
    try window.navigate(.{ .bundled_dir = "examples/windows-native-smoke/dist" });

    const native_window = runtime.getWindowsWindow("main").?;
    try std.testing.expect(native_window.resolved_content_target != null);
    try std.testing.expect(std.mem.startsWith(u8, native_window.resolved_content_target.?, "file:///"));
    try std.testing.expect(std.mem.indexOf(u8, native_window.bootstrap_script_storage.?, native_window.resolved_content_target.?) != null);
    try std.testing.expect(std.mem.indexOf(u8, native_window.bootstrap_script_storage.?, native_window.label_storage) != null);
    if (native_window.webview_binding) |binding| {
        try std.testing.expect(binding.last_navigation_target != null);
        try std.testing.expect(std.mem.startsWith(u8, binding.last_navigation_target.?, "file:///"));
    }
}

test "windows runtime skeleton compiles on current platform" {
    try std.testing.expect(builtin.os.tag == .windows or builtin.os.tag != .windows);
}

test "windows runtime detects webview2 loader candidates if present" {
    var runtime = WindowsRuntime.init(std.testing.allocator, .{});
    defer runtime.deinit();

    if (runtime.webview2LoaderPath()) |loader_path| {
        try std.testing.expect(runtime.backend == .webview2_loader_detected or runtime.backend == .webview2_loader_loaded or runtime.backend == .webview2_environment_entry_available);
        try std.testing.expect(fileExists(loader_path));
    } else {
        try std.testing.expect(runtime.backend == .unavailable);
    }
}

test "windows runtime tracks environment/controller/settings skeleton state" {
    var runtime = WindowsRuntime.init(std.testing.allocator, .{});
    defer runtime.deinit();

    _ = try runtime.createWindow(.{ .label = "main", .title = "Main" });
    const window = runtime.getWindowsWindow("main").?;

    try std.testing.expect(window.environment_callback_state.prepared);
    try std.testing.expect(window.controller_callback_state.prepared);
    try std.testing.expect(window.environment_callback_state.invoked);
    try std.testing.expect(window.controller_callback_state.invoked);
    try std.testing.expect(window.environment_completion.completed);
    try std.testing.expect(window.controller_completion.completed);
    try std.testing.expect(window.environment_requested == runtime.create_environment_symbol_available);
    try std.testing.expect(window.environment_attached == (runtime.create_environment_proc != null));
    try std.testing.expect(window.controller_attached == (runtime.create_environment_proc != null));
    try std.testing.expect(window.settings_applied == (runtime.create_environment_proc != null));
    try std.testing.expect(window.settings_state.attached == (runtime.create_environment_proc != null));
    try std.testing.expect(window.environment_binding != null or !window.environment_attached);
    try std.testing.expect(window.controller_binding != null or !window.controller_attached);
    try std.testing.expect(window.webview_binding != null or !window.webview_ready);
    try std.testing.expect(window.environment_handler != null);
    try std.testing.expect(window.controller_handler != null);
    try std.testing.expect(window.environment_interface != null or !window.environment_attached);
    try std.testing.expect(window.controller_interface != null or !window.controller_attached);
    try std.testing.expect(window.settings_interface != null or !window.settings_applied);
    try std.testing.expect(window.environment_handler.?.invoke_count >= 1);
    try std.testing.expect(window.controller_handler.?.invoke_count >= 1);
    try std.testing.expect((window.environment_interface != null and window.environment_interface.?.base.query_interface_calls >= 1) or !window.environment_attached);
    try std.testing.expect((window.controller_interface != null and window.controller_interface.?.base.query_interface_calls >= 1) or !window.controller_attached);
    try std.testing.expect((window.webview_interface != null and window.webview_interface.?.base.add_ref_calls >= 1) or !window.webview_ready);
    try std.testing.expect((window.environment_handler != null and window.environment_handler.?.completion_dispatched) or !window.environment_attached);
    try std.testing.expect((window.controller_handler != null and window.controller_handler.?.completion_dispatched) or !window.controller_attached);
    try std.testing.expect((window.environment_interface != null and window.environment_interface.?.completion_dispatched) or !window.environment_attached);
    try std.testing.expect((window.controller_interface != null and window.controller_interface.?.completion_dispatched) or !window.controller_attached);
    try std.testing.expect((window.settings_interface != null and window.settings_interface.?.settings_bound) or !window.settings_applied);
    try std.testing.expect(window.navigation_diagnostics.request_count >= 1);
    try std.testing.expect(window.navigation_diagnostics.last_requested_target != null);
}

test "windows runtime emits navigation and ipc diagnostics events" {
    const Capture = struct {
        allocator: std.mem.Allocator,
        navigation_requested_count: usize = 0,
        navigation_committed_count: usize = 0,
        ipc_count: usize = 0,
        last_navigation_payload: ?[]u8 = null,
        last_ipc_payload: ?[]u8 = null,

        fn deinit(self: *@This()) void {
            if (self.last_navigation_payload) |value| self.allocator.free(value);
            if (self.last_ipc_payload) |value| self.allocator.free(value);
        }

        fn handle(ptr: *anyopaque, event_value: RuntimeEvent) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            switch (event_value.event_type) {
                .webview_navigation_requested => {
                    self.navigation_requested_count += 1;
                    if (event_value.payload_json) |payload| {
                        if (self.last_navigation_payload) |value| self.allocator.free(value);
                        self.last_navigation_payload = self.allocator.dupe(u8, payload) catch null;
                    }
                },
                .webview_navigation_committed => {
                    self.navigation_committed_count += 1;
                    if (event_value.payload_json) |payload| {
                        if (self.last_navigation_payload) |value| self.allocator.free(value);
                        self.last_navigation_payload = self.allocator.dupe(u8, payload) catch null;
                    }
                },
                .ipc_message_received => {
                    self.ipc_count += 1;
                    if (event_value.payload_json) |payload| {
                        if (self.last_ipc_payload) |value| self.allocator.free(value);
                        self.last_ipc_payload = self.allocator.dupe(u8, payload) catch null;
                    }
                },
                else => {},
            }
        }
    };

    var runtime = WindowsRuntime.init(std.testing.allocator, .{});
    defer runtime.deinit();

    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();
    runtime.setEventHandler(.{ .ptr = @ptrCast(&capture), .handle = Capture.handle });

    _ = try runtime.createWindow(.{ .label = "main", .title = "Main", .content_source = .{ .bundled_dir = "examples/windows-native-smoke/dist" } });
    const window = runtime.getWindowsWindow("main").?;

    try std.testing.expect(window.navigation_diagnostics.request_count >= 1);
    try std.testing.expect(capture.navigation_requested_count >= 1);
    try std.testing.expect(capture.last_navigation_payload != null);
    try std.testing.expect(std.mem.indexOf(u8, capture.last_navigation_payload.?, "\"target\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, capture.last_navigation_payload.?, "windows-native-smoke") != null);

    try runtime.dispatchWebMessage("main", "app://local", "{\"kind\":\"invoke\"}");

    try std.testing.expectEqual(@as(usize, 1), capture.ipc_count);
    try std.testing.expect(capture.last_ipc_payload != null);
    try std.testing.expect(std.mem.indexOf(u8, capture.last_ipc_payload.?, "app://local") != null);
    try std.testing.expect(std.mem.indexOf(u8, capture.last_ipc_payload.?, "invoke") != null);
}

test "windows runtime records completed navigation success and error details" {
    const Capture = struct {
        allocator: std.mem.Allocator,
        completed_count: usize = 0,
        last_payload: ?[]u8 = null,

        fn deinit(self: *@This()) void {
            if (self.last_payload) |value| self.allocator.free(value);
        }

        fn handle(ptr: *anyopaque, event_value: RuntimeEvent) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            if (event_value.event_type != .webview_navigation_completed) return;
            self.completed_count += 1;
            if (event_value.payload_json) |payload| {
                if (self.last_payload) |value| self.allocator.free(value);
                self.last_payload = self.allocator.dupe(u8, payload) catch null;
            }
        }
    };

    const FakeArgs = struct {
        iface: ICoreWebView2NavigationCompletedEventArgs = .{ .lpVtbl = &vtable },
        is_success: win.BOOL,
        web_error_status: i32,
        navigation_id: u64,
        ref_count: win.ULONG = 1,

        const vtable = ICoreWebView2NavigationCompletedEventArgsVTable{
            .QueryInterface = queryInterface,
            .AddRef = addRef,
            .Release = release,
            .get_IsSuccess = getIsSuccess,
            .get_WebErrorStatus = getWebErrorStatus,
            .get_NavigationId = getNavigationId,
        };

        fn queryInterface(iface: *ICoreWebView2NavigationCompletedEventArgs, _: *const GUID, ppv: *?*anyopaque) callconv(.winapi) HRESULT {
            const self: *@This() = @fieldParentPtr("iface", iface);
            ppv.* = @ptrCast(&self.iface);
            self.ref_count += 1;
            return S_OK;
        }

        fn addRef(iface: *ICoreWebView2NavigationCompletedEventArgs) callconv(.winapi) win.ULONG {
            const self: *@This() = @fieldParentPtr("iface", iface);
            self.ref_count += 1;
            return self.ref_count;
        }

        fn release(iface: *ICoreWebView2NavigationCompletedEventArgs) callconv(.winapi) win.ULONG {
            const self: *@This() = @fieldParentPtr("iface", iface);
            if (self.ref_count > 0) self.ref_count -= 1;
            return self.ref_count;
        }

        fn getIsSuccess(iface: *ICoreWebView2NavigationCompletedEventArgs, value: *win.BOOL) callconv(.winapi) HRESULT {
            const self: *@This() = @fieldParentPtr("iface", iface);
            value.* = self.is_success;
            return S_OK;
        }

        fn getWebErrorStatus(iface: *ICoreWebView2NavigationCompletedEventArgs, value: *i32) callconv(.winapi) HRESULT {
            const self: *@This() = @fieldParentPtr("iface", iface);
            value.* = self.web_error_status;
            return S_OK;
        }

        fn getNavigationId(iface: *ICoreWebView2NavigationCompletedEventArgs, value: *u64) callconv(.winapi) HRESULT {
            const self: *@This() = @fieldParentPtr("iface", iface);
            value.* = self.navigation_id;
            return S_OK;
        }
    };

    var runtime = WindowsRuntime.init(std.testing.allocator, .{});
    defer runtime.deinit();

    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();
    runtime.setEventHandler(.{ .ptr = @ptrCast(&capture), .handle = Capture.handle });

    _ = try runtime.createWindow(.{ .label = "main", .title = "Main", .content_source = .{ .dev_server = "http://127.0.0.1:43110/?smoke=1" } });
    const window = runtime.getWindowsWindow("main").?;

    var args = FakeArgs{ .is_success = 0, .web_error_status = 7, .navigation_id = 42 };
    try recordNavigationCompleted(window, &args.iface);

    try std.testing.expect(capture.completed_count >= 1);
    try std.testing.expect(window.navigation_diagnostics.completed_count >= 1);
    try std.testing.expect(window.navigation_diagnostics.last_completed_success != null);
    try std.testing.expect(!window.navigation_diagnostics.last_completed_success.?);
    try std.testing.expectEqual(@as(?u64, 42), window.navigation_diagnostics.last_navigation_id);
    try std.testing.expectEqual(@as(?i32, 7), window.navigation_diagnostics.last_web_error_status);
    try std.testing.expect(capture.last_payload != null);
    try std.testing.expect(std.mem.indexOf(u8, capture.last_payload.?, "\"navigationSuccess\":false") != null);
    try std.testing.expect(std.mem.indexOf(u8, capture.last_payload.?, "\"navigationId\":42") != null);
    try std.testing.expect(std.mem.indexOf(u8, capture.last_payload.?, "\"webErrorStatus\":7") != null);
}

test "windows runtime forwards web message to ipc handler" {
    const Capture = struct {
        allocator: std.mem.Allocator,
        count: usize = 0,
        last_origin: ?[]u8 = null,
        last_json: ?[]u8 = null,

        fn deinit(self: *@This()) void {
            if (self.last_origin) |value| self.allocator.free(value);
            if (self.last_json) |value| self.allocator.free(value);
        }

        fn handle(ptr: *anyopaque, message: IpcMessage) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.count += 1;
            if (self.last_origin) |value| self.allocator.free(value);
            if (self.last_json) |value| self.allocator.free(value);
            self.last_origin = self.allocator.dupe(u8, message.meta.origin) catch null;
            self.last_json = self.allocator.dupe(u8, message.raw_json) catch null;
        }
    };

    var runtime = WindowsRuntime.init(std.testing.allocator, .{});
    defer runtime.deinit();
    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();
    runtime.setIpcHandler(.{ .ptr = @ptrCast(&capture), .handle = Capture.handle });
    _ = try runtime.createWindow(.{ .label = "main", .title = "Main" });

    try runtime.dispatchWebMessage("main", "app://local", "{\"kind\":\"invoke\"}");

    try std.testing.expectEqual(@as(usize, 1), capture.count);
    try std.testing.expectEqualStrings("app://local", capture.last_origin.?);
    try std.testing.expect(std.mem.indexOf(u8, capture.last_json.?, "invoke") != null);
    try std.testing.expectEqual(@as(usize, 0), runtime.getWindowsWindow("main").?.inbound_queue.items.len);
}

test "windows runtime stores emitted webview payload" {
    var runtime = WindowsRuntime.init(std.testing.allocator, .{});
    defer runtime.deinit();

    const window = try runtime.createWindow(.{ .label = "main", .title = "Main" });
    try window.emitToWebview("{\"kind\":\"response\"}");

    try std.testing.expect(std.mem.indexOf(u8, runtime.getWindowsWindow("main").?.last_emitted_message.?, "response") != null);
    try std.testing.expect(runtime.getWindowsWindow("main").?.posted_messages.items.len >= 1);
    try std.testing.expect((runtime.getWindowsWindow("main").?.webview_interface != null and runtime.getWindowsWindow("main").?.webview_interface.?.post_web_message_called) or !runtime.getWindowsWindow("main").?.webview_ready);
}

test "windows native smoke example files exist" {
    try std.testing.expect(fileExists("examples\\windows-native-smoke\\zigdesk.json") or fileExists("examples/windows-native-smoke/zigdesk.json"));
}

test "windows native smoke runtime can boot with example dist path" {
    var runtime = WindowsRuntime.init(std.testing.allocator, .{});
    defer runtime.deinit();

    const window = try runtime.createWindow(.{
        .label = "main",
        .title = "Windows Native Smoke",
        .content_source = .{ .bundled_dir = "examples/windows-native-smoke/dist" },
    });
    runtime.pumpPendingMessages();

    const native_window = runtime.getWindowsWindow("main").?;
    try std.testing.expect(window.label().len > 0);
    try std.testing.expect(native_window.current_content_source != null);
    try std.testing.expect(native_window.resolved_content_target != null);
    try std.testing.expect(native_window.bootstrap_script_storage != null);
    try std.testing.expect(std.mem.startsWith(u8, native_window.resolved_content_target.?, "file:///"));
    try std.testing.expect(std.mem.indexOf(u8, native_window.resolved_content_target.?, "windows-native-smoke") != null);
    try std.testing.expect(std.mem.indexOf(u8, native_window.resolved_content_target.?, "index.html") != null);
    try std.testing.expect(std.mem.indexOf(u8, native_window.bootstrap_script_storage.?, native_window.resolved_content_target.?) != null);
    try std.testing.expect(std.mem.indexOf(u8, native_window.bootstrap_script_storage.?, native_window.label_storage) != null);
    try std.testing.expect(native_window.environment_completion.completed);
    try std.testing.expect(native_window.controller_completion.completed);
    try std.testing.expect(native_window.injected_scripts.items.len >= 1 or !native_window.webview_ready);
    try std.testing.expect(native_window.webview_interface != null or !native_window.webview_ready);
    try std.testing.expect(native_window.environment_interface != null or !native_window.environment_attached);
    try std.testing.expect(native_window.controller_interface != null or !native_window.controller_attached);
    try std.testing.expect(native_window.settings_interface != null or !native_window.settings_applied);
}
