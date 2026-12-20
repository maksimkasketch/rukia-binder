;@Ahk2Exe-SetMainIcon RukiaBinder.ico
;@Ahk2Exe-SetProductName Rukia Binder
;@Ahk2Exe-SetDescription Rukia Binder
;@Ahk2Exe-SetVersion 3.31.0.0
#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn All, Off
#Include lib\JSON.ahk
class WebView2 {
static create(hwnd := -3, callback?, createdEnvironment := 0, dataDir := '', edgeRuntime := '', options := 0, dllPathOrFuncPtr := 'WebView2Loader.dll') {
p := createdEnvironment ? createdEnvironment.CreateCoreWebView2ControllerAsync(hwnd) :
this.CreateControllerAsync(hwnd, options, dataDir, edgeRuntime, dllPathOrFuncPtr)
if !IsSet(callback)
return p.await()
p.then(callback)
}
static CreateControllerAsync(hwnd := -3, options := 0, dataDir := '', edgeRuntime := '', dllPathOrFuncPtr := 'WebView2Loader.dll') {
return this.CreateEnvironmentAsync(options, dataDir, edgeRuntime, dllPathOrFuncPtr)
.then(r => r.CreateCoreWebView2ControllerAsync(hwnd))
}
static CreateEnvironmentAsync(options := 0, dataDir := '', edgeRuntime := '', dllPathOrFuncPtr := 'WebView2Loader.dll') {
if !(dllPathOrFuncPtr is Integer) {
if !FileExist(dllPathOrFuncPtr) && FileExist(t := A_LineFile '\..\' (A_PtrSize * 8) 'bit\WebView2Loader.dll')
dllPathOrFuncPtr := t
dllPathOrFuncPtr .= '\CreateCoreWebView2EnvironmentWithOptions'
}
if !edgeRuntime {
ver := '0.0.0.0'
for root in [EnvGet('ProgramFiles(x86)'), A_AppData '\..\Local']
loop files root '\Microsoft\EdgeWebView\Application\*', 'D'
if RegExMatch(A_LoopFilePath, '\\([\d.]+)$', &m) && VerCompare(m[1], ver) > 0
edgeRuntime := A_LoopFileFullPath, ver := m[1]
}
if options && !(options is this.EnvironmentOptions) {
if !options.HasOwnProp('TargetCompatibleBrowserVersion')
options.TargetCompatibleBrowserVersion := ver
options := this.EnvironmentOptions(options)
}
DllCall(dllPathOrFuncPtr, 'str', edgeRuntime,
'str', dataDir || RegExReplace(A_AppData, 'Roaming$', 'Local\Microsoft\Edge\User Data'), 'ptr', options,
'ptr', this.AsyncHandler(&p, this.Environment), 'hresult')
return p
}
static CreateFileStream(filePath, mode := 'r') {
DllCall('shlwapi\SHCreateStreamOnFileEx', 'wstr', filePath, 'uint',
InStr(mode, 'w') && (!InStr(mode, 'r') || !FileExist(filePath) ? 0x1002 : 2),
'uint', 128, 'int', 0, 'ptr', 0, 'ptr*', s := this.Stream(), 'hresult')
return s
}
static CreateMemStream(ptr := 0, size := 0) {
(s := this.Stream()).Ptr := DllCall('shlwapi\SHCreateMemStream', 'ptr', ptr,
'uint', size || ptr && ptr.Size, 'ptr')
return s
}
static CreateTextStream(text, encoding := 'utf-8') {
if encoding = 'utf-16'
return this.CreateMemStream(StrPtr(text), StrLen(text) << 1)
StrPut(text, buf := Buffer(StrPut(text, encoding) - 1), encoding)
return this.CreateMemStream(buf)
}
static AsyncHandler(&p, wrapper := 0) {
p := Promise(executor.Bind(&ret, wrapper))
return ret
static executor(&ret, type, resolve, reject) {
(ret := WebView2.Handler(handler, 3 - !type)).reject := reject
ret.resolve := type && type !== Integer ? r => resolve(type(r)) : resolve
}
static handler(this, err, result := '') {
this := ObjFromPtrAddRef(NumGet(this, A_PtrSize, 'ptr'))
if err && (!result || err !== 0x80070057)
(this.reject)(OSError(err))
else
(this.resolve)(result)
}
}
static TypedHandler(invoke, cls, ea := 0) {
e := WebView2.Handler(handler)
e.invoke := invoke, e.cls := cls, e.ea := ea || v => v
return e
static handler(this, sender, args) {
this := ObjFromPtrAddRef(NumGet(this, A_PtrSize, 'ptr'))
(this.invoke)((this.cls)(sender), (this.ea)(args))
}
}
class Base {
static Prototype.Ptr := 0
static DefaultIID {
set {
this.Prototype.DefineProp('Ptr', { set: QueryInterface })
QueryInterface(this, ptr) {
if !ptr
return
obj := ComObjQuery(ptr, Value)
if ptr !== nptr := ComObjValue(obj)
ObjRelease(ptr), ObjAddRef(ptr := nptr)
this.DefineProp('Ptr', { value: ptr })
}
}
}
static __New() {
pthis := ObjPtr(this)
for k in (proto := this.Prototype).OwnProps() {
if SubStr(k, 1, 4) !== 'add_'
continue
if ObjHasOwnProp(WebView2, ea := SubStr(k, 5) 'EventArgs') ||
ObjHasOwnProp(WebView2, ea := StrReplace(ea, 'Frame'))
ea := WebView2.%ea%
else ea := 0
proto.DefineProp(k, { call: add_handler.Bind(proto.%k%, pthis, ea) })
}
static add_handler(method, pcls, ea, this, handler) {
if !IsInteger(handler) && !(handler is WebView2.Handler) {
if !HasMethod(handler, , 2)
throw TypeError('Handler function requires 2 parameters.')
handler := WebView2.TypedHandler(handler, ObjFromPtrAddRef(pcls), ea)
}
return method(this, handler)
}
}
__New(ptr := 0) => ptr && (ObjAddRef(ptr), this.Ptr := ptr)
__Delete() => (ptr := this.ptr) && ObjRelease(ptr)
__Call(Name, Params) {
if HasMethod(this, Name 'Async')
return this.%Name%Async(Params*).await()
if HasMethod(this, 'add_' Name)
return { ptr: this.ptr, __Delete: this.remove_%Name%.Bind(, this.add_%Name%(Params[1])) }
throw MethodError('This value of type "' this.__Class '" has no method named "' Name '".', -1)
}
as(cls, iid?) {
ptr := ComObjValue(obj := ComObjQuery(this, iid ?? cls.IID))
if ptr == this.Ptr
ObjSetBase(this, cls.Prototype)
else if this is cls
ObjRelease(this.Ptr), ObjAddRef(this.Ptr := ptr)
else return cls(ptr)
return this
}
unique() {
static caches := Map()
if ptr := caches.Get(this.Ptr, 0)
return ObjFromPtrAddRef(ptr)
if ptr := this.Ptr {
caches[ptr] := ObjPtr(this)
cache := { Ptr: ptr, __Delete: this => caches.Delete(this.Ptr) }
this.DefineProp('unique', { call: (this) => (cache, this) })
}
return this
}
}
class List extends WebView2.Base {
__Item[index] => this.GetValueAtIndex(index)
__Enum(n) {
if n = 1
return (n := this.Count, i := 0, (&v) => i < n ? (v := this.GetValueAtIndex(i++), true) : false)
return (n := this.Count, i := 0, (&k, &v, *) => i < n ? (v := this.GetValueAtIndex(k := i++), true) : false)
}
}
class AcceleratorKeyPressedEventArgs extends WebView2.Base {
static IID := '{9f760f8a-fb79-42be-9990-7b56900fa9c7}'
KeyEventKind => (ComCall(3, this, 'int*', &keyEventKind := 0), keyEventKind)
VirtualKey => (ComCall(4, this, 'uint*', &virtualKey := 0), virtualKey)
KeyEventLParam => (ComCall(5, this, 'int*', &lParam := 0), lParam)
PhysicalKeyStatus => (ComCall(6, this, 'ptr*', physicalKeyStatus := WebView2.PHYSICAL_KEY_STATUS()), physicalKeyStatus)
Handled {
get => (ComCall(7, this, 'int*', &handled := 0), handled)
set => ComCall(8, this, 'int', Value)
}
static IID_2 := '{03b2c8c8-7799-4e34-bd66-ed26aa85f2bf}'
IsBrowserAcceleratorKeyEnabled {
get => (ComCall(9, this, 'int*', &value := 0), value)
set => ComCall(10, this, 'int', Value)
}
}
class BasicAuthenticationRequestedEventArgs extends WebView2.Base {
static IID := '{ef05516f-d897-4f9e-b672-d8e2307a3fb0}'
Uri => (ComCall(3, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Challenge => (ComCall(4, this, 'ptr*', &challenge := 0), CoTaskMem_String(challenge))
Response => (ComCall(5, this, 'ptr*', response := WebView2.BasicAuthenticationResponse()), response)
Cancel {
get => (ComCall(6, this, 'int*', &cancel := 0), cancel)
set => ComCall(7, this, 'int', Value)
}
GetDeferral() => (ComCall(8, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
}
class BasicAuthenticationResponse extends WebView2.Base {
UserName {
get => (ComCall(3, this, 'ptr*', &userName := 0), CoTaskMem_String(userName))
set => ComCall(4, this, 'wstr', Value)
}
Password {
get => (ComCall(5, this, 'ptr*', &password := 0), CoTaskMem_String(password))
set => ComCall(6, this, 'wstr', Value)
}
}
class BrowserExtension extends WebView2.Base {
static IID := '{7EF7FFA0-FAC5-462C-B189-3D9EDBE575DA}'
Id => (ComCall(3, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Name => (ComCall(4, this, 'ptr*', &value := 0), CoTaskMem_String(value))
RemoveAsync() => (ComCall(5, this, 'ptr', WebView2.AsyncHandler(&p)), p)
IsEnabled => (ComCall(6, this, 'int*', &value := 0), value)
EnableAsync(isEnabled) => (ComCall(7, this, 'int', isEnabled, 'ptr', WebView2.AsyncHandler(&p)), p)
}
class BrowserExtensionList extends WebView2.List {
static IID := '{2EF3D2DC-BD5F-4F4D-90AF-FD67798F0C2F}'
Count => (ComCall(3, this, 'uint*', &count := 0), count)
GetValueAtIndex(index) => (ComCall(4, this, 'uint', index, 'ptr*', extension := WebView2.BrowserExtension()), extension)
}
class BrowserProcessExitedEventArgs extends WebView2.Base {
static IID := '{1f00663f-af8c-4782-9cdd-dd01c52e34cb}'
BrowserProcessExitKind => (ComCall(3, this, 'int*', &browserProcessExitKind := 0), browserProcessExitKind)
BrowserProcessId => (ComCall(4, this, 'uint*', &value := 0), value)
}
class Certificate extends WebView2.Base {
static IID := '{C5FB2FCE-1CAC-4AEE-9C79-5ED0362EAAE0}'
Subject => (ComCall(3, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Issuer => (ComCall(4, this, 'ptr*', &value := 0), CoTaskMem_String(value))
ValidFrom => (ComCall(5, this, 'double*', &value := 0), value)
ValidTo => (ComCall(6, this, 'double*', &value := 0), value)
DerEncodedSerialNumber => (ComCall(7, this, 'ptr*', &value := 0), CoTaskMem_String(value))
DisplayName => (ComCall(8, this, 'ptr*', &value := 0), CoTaskMem_String(value))
ToPemEncoding() => (ComCall(9, this, 'ptr*', &pemEncodedData := 0), CoTaskMem_String(pemEncodedData))
PemEncodedIssuerCertificateChain => (ComCall(10, this, 'ptr*', value := WebView2.StringCollection()), value)
}
class CompositionController extends WebView2.Base {
static IID := '{3df9b733-b9ae-4a15-86b4-eb9ee9826469}'
RootVisualTarget {
get => (ComCall(3, this, 'ptr*', &target := 0), ComValue(0xd, target))
set => ComCall(4, this, 'ptr', Value)
}
SendMouseInput(eventKind, virtualKeys, mouseData, point) => ComCall(5, this, 'int', eventKind, 'int', virtualKeys, 'uint', mouseData, 'int64', point)
SendPointerInput(eventKind, pointerInfo) => ComCall(6, this, 'int', eventKind, 'ptr', pointerInfo)
Cursor => (ComCall(7, this, 'ptr*', &cursor := 0), cursor)
SystemCursorId => (ComCall(8, this, 'uint*', &systemCursorId := 0), systemCursorId)
add_CursorChanged(eventHandler) => (ComCall(9, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_CursorChanged(token) => ComCall(10, this, 'int64', token)
static IID_2 := '{0b6a3d24-49cb-4806-ba20-b5e0734a7b26}'
AutomationProvider => (ComCall(11, this, 'ptr*', &provider := 0), ComValue(0xd, provider))
static IID_3 := '{9570570e-4d76-4361-9ee1-f04d0dbdfb1e}'
DragEnter(dataObject, keyState, point, peffect) => ComCall(12, this, 'ptr', dataObject, 'uint', keyState, 'int64', point, 'ptr', peffect)
DragLeave() => ComCall(13, this)
DragOver(keyState, point, peffect) => ComCall(14, this, 'uint', keyState, 'int64', point, 'ptr', peffect)
Drop(dataObject, keyState, point, peffect) => ComCall(15, this, 'ptr', dataObject, 'uint', keyState, 'int64', point, 'ptr', peffect)
static IID_4 := '{7C367B9B-3D2B-450F-9E58-D61A20F486AA}'
GetNonClientRegionAtPoint(point) => (ComCall(16, this, 'int64', point, 'int*', &value := 0), value)
QueryNonClientRegion(kind) => (ComCall(17, this, 'int', kind, 'ptr*', rects := WebView2.RegionRectCollectionView()), rects)
add_NonClientRegionChanged(eventHandler) => (ComCall(18, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_NonClientRegionChanged(token) => ComCall(19, this, 'int64', token)
}
class Controller extends WebView2.Base {
static IID := '{4d00c0d1-9434-4eb6-8078-8697a560334f}'
Fill() {
if !this.ptr
return
DllCall('user32\GetClientRect', 'ptr', this.ParentWindow, 'ptr', RECT := Buffer(16))
this.Bounds := RECT
return this
}
IsVisible {
get => (ComCall(3, this, 'int*', &isVisible := 0), isVisible)
set => ComCall(4, this, 'int', Value)
}
Bounds {
get => (ComCall(5, this, 'ptr', bounds := WebView2.RECT()), bounds)
set => A_PtrSize = 8 ? ComCall(6, this, 'ptr', Value) : ComCall(6, this, 'int64', NumGet(Value, 'int64'), 'int64', NumGet(Value, 8, 'int64'))
}
ZoomFactor {
get => (ComCall(7, this, 'double*', &zoomFactor := 0), zoomFactor)
set => ComCall(8, this, 'double', Value)
}
add_ZoomFactorChanged(eventHandler) => (ComCall(9, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ZoomFactorChanged(token) => ComCall(10, this, 'int64', token)
SetBoundsAndZoomFactor(bounds, zoomFactor) => (A_PtrSize = 8 ? ComCall(11, this, 'ptr', bounds, 'double', zoomFactor) : ComCall(11, this, 'int64', NumGet(bounds, 'int64'), 'int64', NumGet(bounds, 8, 'int64'), 'double', zoomFactor))
MoveFocus(reason) => ComCall(12, this, 'int', reason)
add_MoveFocusRequested(eventHandler) => (ComCall(13, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_MoveFocusRequested(token) => ComCall(14, this, 'int64', token)
add_GotFocus(eventHandler) => (ComCall(15, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_GotFocus(token) => ComCall(16, this, 'int64', token)
add_LostFocus(eventHandler) => (ComCall(17, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_LostFocus(token) => ComCall(18, this, 'int64', token)
add_AcceleratorKeyPressed(eventHandler) => (ComCall(19, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_AcceleratorKeyPressed(token) => ComCall(20, this, 'int64', token)
ParentWindow {
get => (ComCall(21, this, 'ptr*', &parentWindow := 0), parentWindow)
set => ComCall(22, this, 'ptr', Value)
}
NotifyParentWindowPositionChanged() => ComCall(23, this)
Close() => ComCall(24, this)
CoreWebView2 => (ComCall(25, this, 'ptr*', coreWebView2 := WebView2.Core()), coreWebView2)
static IID_2 := '{c979903e-d4ca-4228-92eb-47ee3fa96eab}'
DefaultBackgroundColor {
get => (ComCall(26, this, 'uint*', &backgroundColor := 0), backgroundColor)
set => ComCall(27, this, 'uint', Value)
}
static IID_3 := '{f9614724-5d2b-41dc-aef7-73d62b51543b}'
RasterizationScale {
get => (ComCall(28, this, 'double*', &scale := 0), scale)
set => ComCall(29, this, 'double', Value)
}
ShouldDetectMonitorScaleChanges {
get => (ComCall(30, this, 'int*', &value := 0), value)
set => ComCall(31, this, 'int', Value)
}
add_RasterizationScaleChanged(eventHandler) => (ComCall(32, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_RasterizationScaleChanged(token) => ComCall(33, this, 'int64', token)
BoundsMode {
get => (ComCall(34, this, 'int*', &boundsMode := 0), boundsMode)
set => ComCall(35, this, 'int', Value)
}
static IID_4 := '{97d418d5-a426-4e49-a151-e1a10f327d9e}'
AllowExternalDrop {
get => (ComCall(36, this, 'int*', &value := 0), value)
set => ComCall(37, this, 'int', Value)
}
}
class ControllerOptions extends WebView2.Base {
static IID := '{12aae616-8ccb-44ec-bcb3-eb1831881635}'
ProfileName {
get => (ComCall(3, this, 'ptr*', &value := 0), CoTaskMem_String(value))
set => ComCall(4, this, 'wstr', Value)
}
IsInPrivateModeEnabled {
get => (ComCall(5, this, 'int*', &value := 0), value)
set => ComCall(6, this, 'int', Value)
}
static IID_2 := '{06c991d8-9e7e-11ed-a8fc-0242ac120002}'
ScriptLocale {
get => (ComCall(7, this, 'ptr*', &value := 0), CoTaskMem_String(value))
set => ComCall(8, this, 'wstr', Value)
}
}
class ContentLoadingEventArgs extends WebView2.Base {
static IID := '{0c8a1275-9b6b-4901-87ad-70df25bafa6e}'
IsErrorPage => (ComCall(3, this, 'int*', &isErrorPage := 0), isErrorPage)
NavigationId => (ComCall(4, this, 'int64*', &navigationId := 0), navigationId)
}
class ContextMenuItem extends WebView2.Base {
static IID := '{7aed49e3-a93f-497a-811c-749c6b6b6c65}'
Name => (ComCall(3, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Label => (ComCall(4, this, 'ptr*', &value := 0), CoTaskMem_String(value))
CommandId => (ComCall(5, this, 'int*', &value := 0), value)
ShortcutKeyDescription => (ComCall(6, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Icon => (ComCall(7, this, 'ptr*', value := WebView2.Stream()), value)
Kind => (ComCall(8, this, 'int*', &value := 0), value)
IsEnabled {
set => ComCall(9, this, 'int', Value)
get => (ComCall(10, this, 'int*', &value := 0), value)
}
IsChecked {
set => ComCall(11, this, 'int', Value)
get => (ComCall(12, this, 'int*', &value := 0), value)
}
Children => (ComCall(13, this, 'ptr*', value := WebView2.ContextMenuItemCollection()), value)
add_CustomItemSelected(eventHandler) => (ComCall(14, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_CustomItemSelected(token) => ComCall(15, this, 'int64', token)
}
class ContextMenuItemCollection extends WebView2.List {
static IID := '{f562a2f5-c415-45cf-b909-d4b7c1e276d3}'
Count => (ComCall(3, this, 'uint*', &value := 0), value)
GetValueAtIndex(index) => (ComCall(4, this, 'uint', index, 'ptr*', value := WebView2.ContextMenuItem()), value)
RemoveValueAtIndex(index) => ComCall(5, this, 'uint', index)
InsertValueAtIndex(index, value) => ComCall(6, this, 'uint', index, 'ptr', value)
}
class ContextMenuRequestedEventArgs extends WebView2.Base {
static IID := '{a1d309ee-c03f-11eb-8529-0242ac130003}'
MenuItems => (ComCall(3, this, 'ptr*', value := WebView2.ContextMenuItemCollection()), value)
ContextMenuTarget => (ComCall(4, this, 'ptr*', value := WebView2.ContextMenuTarget()), value)
Location => (ComCall(5, this, 'int64*', &value := 0), value)
SelectedCommandId {
set => ComCall(6, this, 'int', Value)
get => (ComCall(7, this, 'int*', &value := 0), value)
}
Handled {
set => ComCall(8, this, 'int', Value)
get => (ComCall(9, this, 'int*', &value := 0), value)
}
GetDeferral() => (ComCall(10, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
}
class ContextMenuTarget extends WebView2.Base {
static IID := '{b8611d99-eed6-4f3f-902c-a198502ad472}'
Kind => (ComCall(3, this, 'int*', &value := 0), value)
IsEditable => (ComCall(4, this, 'int*', &value := 0), value)
IsRequestedForMainFrame => (ComCall(5, this, 'int*', &value := 0), value)
PageUri => (ComCall(6, this, 'ptr*', &value := 0), CoTaskMem_String(value))
FrameUri => (ComCall(7, this, 'ptr*', &value := 0), CoTaskMem_String(value))
HasLinkUri => (ComCall(8, this, 'int*', &value := 0), value)
LinkUri => (ComCall(9, this, 'ptr*', &value := 0), CoTaskMem_String(value))
HasLinkText => (ComCall(10, this, 'int*', &value := 0), value)
LinkText => (ComCall(11, this, 'ptr*', &value := 0), CoTaskMem_String(value))
HasSourceUri => (ComCall(12, this, 'int*', &value := 0), value)
SourceUri => (ComCall(13, this, 'ptr*', &value := 0), CoTaskMem_String(value))
HasSelection => (ComCall(14, this, 'int*', &value := 0), value)
Selection => (ComCall(15, this, 'ptr*', &value := 0), CoTaskMem_String(value))
}
class Cookie extends WebView2.Base {
static IID := '{AD26D6BE-1486-43E6-BF87-A2034006CA21}'
Name => (ComCall(3, this, 'ptr*', &name := 0), CoTaskMem_String(name))
Value {
get => (ComCall(4, this, 'ptr*', &value := 0), CoTaskMem_String(value))
set => ComCall(5, this, 'wstr', Value)
}
Domain => (ComCall(6, this, 'ptr*', &domain := 0), CoTaskMem_String(domain))
Path => (ComCall(7, this, 'ptr*', &path := 0), CoTaskMem_String(path))
Expires {
get => (ComCall(8, this, 'double*', &expires := 0), expires)
set => ComCall(9, this, 'double', Value)
}
IsHttpOnly {
get => (ComCall(10, this, 'int*', &isHttpOnly := 0), isHttpOnly)
set => ComCall(11, this, 'int', Value)
}
SameSite {
get => (ComCall(12, this, 'int*', &sameSite := 0), sameSite)
set => ComCall(13, this, 'int', Value)
}
IsSecure {
get => (ComCall(14, this, 'int*', &isSecure := 0), isSecure)
set => ComCall(15, this, 'int', Value)
}
IsSession => (ComCall(16, this, 'int*', &isSession := 0), isSession)
}
class CookieList extends WebView2.List {
static IID := '{F7F6F714-5D2A-43C6-9503-346ECE02D186}'
Count => (ComCall(3, this, 'uint*', &count := 0), count)
GetValueAtIndex(index) => (ComCall(4, this, 'uint', index, 'ptr*', cookie := WebView2.Cookie()), cookie)
}
class CookieManager extends WebView2.Base {
static IID := '{177CD9E7-B6F5-451A-94A0-5D7A3A4C4141}'
CreateCookie(name, value, domain, path) => (ComCall(3, this, 'wstr', name, 'wstr', value, 'wstr', domain, 'wstr', path, 'ptr*', cookie := WebView2.Cookie()), cookie)
CopyCookie(cookieParam) => (ComCall(4, this, 'ptr', cookieParam, 'ptr*', cookie := WebView2.Cookie()), cookie)
GetCookiesAsync(uri) => (ComCall(5, this, 'wstr', uri, 'ptr', WebView2.AsyncHandler(&p, WebView2.CookieList)), p)
AddOrUpdateCookie(cookie) => ComCall(6, this, 'ptr', cookie)
DeleteCookie(cookie) => ComCall(7, this, 'ptr', cookie)
DeleteCookies(name, uri) => ComCall(8, this, 'wstr', name, 'wstr', uri)
DeleteCookiesWithDomainAndPath(name, domain, path) => ComCall(9, this, 'wstr', name, 'wstr', domain, 'wstr', path)
DeleteAllCookies() => ComCall(10, this)
}
class Core extends WebView2.Base {
static IID := '{76eceacb-0462-4d94-ac83-423a6793775e}'
InjectAhkComponent() {
static _ := !Promise.Prototype.DefineProp('then', {
call: (this, resolve, reject) => !this.onSettled(resolve, err => reject(IsObject(err) ? err.Message : err)) })
script := '
			(
			(function () {
				const { objectSerializer: OS, remoteMessenger: RM, remoteRefTracker: RRT } = (window.ahk = chrome.webview.hostObjects)._options;
				if (Object.hasOwn(OS, 'createKnownRemoteProxy'))
					return;
				const ahk_fns = ['call', 'get', 'set'];
				const { _serializationOptionsPropertyName: SOPN, createKnownRemoteProxy: CKRP } = OS;
				ahk._options.forceLocalProperties.push(...ahk_fns);
				OS.createKnownRemoteProxy = function (objId, thenable, sync, debugId, basis, hostKeyNames) {
					const proxy = CKRP.call(OS, objId, thenable, sync, debugId, basis, hostKeyNames);
					if (!basis && objId) {
						for (const k of ahk_fns) proxy.setLocalProperty(k, invoke.bind(proxy, k === 'call' ? 'apply' : k))
						thenable || proxy.setLocalProperty('then', then.bind(proxy));
					}
					return proxy;
				};
				function then(onfulfilled, onrejected) {
					return new Promise(async (resolve, reject) => {
						let thenable = this._debugId.at(-1) !== '\x05then()';
						try { thenable && await invoke.call(this, 'apply', '\x05then', resolve, err => reject(new Error(err))); }
						catch { thenable = false; }
						thenable || (delete this.then, resolve(this));
					}).then(onfulfilled, onrejected);
				}
				function invoke(operation, methodName, ...parameters) {
					const debugId = this._debugId.concat(operation === 'apply' ? (methodName ??= '') + '()' : methodName ||= '__item');
					if (!Object.hasOwn(this, '_resultObjectId')) {
						const promise = RM.postRequestMessage(this._remoteObjectId, methodName, operation, parameters);
						const resolve = getResult.bind(null, false, promise._callId, operation, debugId);
						return promise.then(resolve, resolve);
					}
					const callId = RM._idGenerator.getNextId();
					return getResult(true, operation, callId, debugId, RM._postRemoteProxyMessage(this._resultObjectId, methodName, {
						kind: "request", options: { operation, typedArrayIndices: RM.GetTypedArrayParametersIndices(parameters) }, parameters,
					}, callId, true));
				}
				function getResult(sync, operation, callId, debugId, rawResult) {
					const { error, has_object, result } = rawResult.parameters;
					if (error !== undefined)
						throw new Error(OS.deserialize(sync, false, debugId, error));
					if (has_object && result.hasOwnProperty(SOPN)) {
						if (operation === 'get') {
							const options = result[SOPN];
							if (options.seq_no && options.cache_able && options.groupId === 'native') {
								RRT.addSequenceId(options.seq_no), RRT._releaseObjectsCallback(RRT._maxRemoteSequenceId, options.remoteObjectId);
								delete OS._paramTracker[callId];
								return undefined;
							}
						}
						result.callId = callId;
					}
					const val = OS.deserialize(false, has_object, debugId, result);
					delete OS._paramTracker[callId];
					return val;
				}
			})();
)'
this.ExecuteScriptAsync(script)
return this.AddScriptToExecuteOnDocumentCreatedAsync(script)
}
Settings => (ComCall(3, this, 'ptr*', settings := WebView2.Settings()), settings)
Source => (ComCall(4, this, 'ptr*', &uri := 0), CoTaskMem_String(uri))
Navigate(uri) => ComCall(5, this, 'wstr', uri)
NavigateToString(htmlContent) => ComCall(6, this, 'wstr', htmlContent)
add_NavigationStarting(eventHandler) => (ComCall(7, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_NavigationStarting(token) => ComCall(8, this, 'int64', token)
add_ContentLoading(eventHandler) => (ComCall(9, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ContentLoading(token) => ComCall(10, this, 'int64', token)
add_SourceChanged(eventHandler) => (ComCall(11, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_SourceChanged(token) => ComCall(12, this, 'int64', token)
add_HistoryChanged(eventHandler) => (ComCall(13, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_HistoryChanged(token) => ComCall(14, this, 'int64', token)
add_NavigationCompleted(eventHandler) => (ComCall(15, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_NavigationCompleted(token) => ComCall(16, this, 'int64', token)
add_FrameNavigationStarting(eventHandler) => (ComCall(17, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_FrameNavigationStarting(token) => ComCall(18, this, 'int64', token)
add_FrameNavigationCompleted(eventHandler) => (ComCall(19, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_FrameNavigationCompleted(token) => ComCall(20, this, 'int64', token)
add_ScriptDialogOpening(eventHandler) => (ComCall(21, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ScriptDialogOpening(token) => ComCall(22, this, 'int64', token)
add_PermissionRequested(eventHandler) => (ComCall(23, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_PermissionRequested(token) => ComCall(24, this, 'int64', token)
add_ProcessFailed(eventHandler) => (ComCall(25, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ProcessFailed(token) => ComCall(26, this, 'int64', token)
AddScriptToExecuteOnDocumentCreatedAsync(javaScript) => (ComCall(27, this, 'wstr', javaScript, 'ptr', WebView2.AsyncHandler(&p, StrGet)), p)
RemoveScriptToExecuteOnDocumentCreated(id) => ComCall(28, this, 'wstr', id)
ExecuteScriptAsync(javaScript) => (ComCall(29, this, 'wstr', javaScript, 'ptr', WebView2.AsyncHandler(&p, StrGet)), p)
CapturePreviewAsync(imageFormat, imageStream) => (ComCall(30, this, 'int', imageFormat, 'ptr', imageStream, 'ptr', WebView2.AsyncHandler(&p)), p)
Reload() => ComCall(31, this)
PostWebMessageAsJson(webMessageAsJson) => ComCall(32, this, 'wstr', webMessageAsJson)
PostWebMessageAsString(webMessageAsString) => ComCall(33, this, 'wstr', webMessageAsString)
add_WebMessageReceived(eventHandler) => (ComCall(34, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_WebMessageReceived(token) => ComCall(35, this, 'int64', token)
CallDevToolsProtocolMethodAsync(methodName, parametersAsJson) => (ComCall(36, this, 'wstr', methodName, 'wstr', parametersAsJson, 'ptr', WebView2.AsyncHandler(&p, StrGet)), p)
BrowserProcessId => (ComCall(37, this, 'uint*', &value := 0), value)
CanGoBack => (ComCall(38, this, 'int*', &canGoBack := 0), canGoBack)
CanGoForward => (ComCall(39, this, 'int*', &canGoForward := 0), canGoForward)
GoBack() => ComCall(40, this)
GoForward() => ComCall(41, this)
GetDevToolsProtocolEventReceiver(eventName) => (ComCall(42, this, 'wstr', eventName, 'ptr*', receiver := WebView2.DevToolsProtocolEventReceiver()), receiver)
Stop() => ComCall(43, this)
add_NewWindowRequested(eventHandler) => (ComCall(44, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_NewWindowRequested(token) => ComCall(45, this, 'int64', token)
add_DocumentTitleChanged(eventHandler) => (ComCall(46, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_DocumentTitleChanged(token) => ComCall(47, this, 'int64', token)
DocumentTitle => (ComCall(48, this, 'ptr*', &title := 0), CoTaskMem_String(title))
AddHostObjectToScript(name, object) => ComCall(49, this, 'wstr', name, 'ptr', ComVar(object))
RemoveHostObjectFromScript(name) => ComCall(50, this, 'wstr', name)
OpenDevToolsWindow() => ComCall(51, this)
add_ContainsFullScreenElementChanged(eventHandler) => (ComCall(52, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ContainsFullScreenElementChanged(token) => ComCall(53, this, 'int64', token)
ContainsFullScreenElement => (ComCall(54, this, 'int*', &containsFullScreenElement := 0), containsFullScreenElement)
add_WebResourceRequested(eventHandler) => (ComCall(55, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_WebResourceRequested(token) => ComCall(56, this, 'int64', token)
AddWebResourceRequestedFilter(uri, resourceContext) => ComCall(57, this, 'wstr', uri, 'int', resourceContext)
RemoveWebResourceRequestedFilter(uri, resourceContext) => ComCall(58, this, 'wstr', uri, 'int', resourceContext)
add_WindowCloseRequested(eventHandler) => (ComCall(59, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_WindowCloseRequested(token) => ComCall(60, this, 'int64', token)
static IID_2 := '{9E8F0CF8-E670-4B5E-B2BC-73E061E3184C}'
add_WebResourceResponseReceived(eventHandler) => (ComCall(61, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_WebResourceResponseReceived(token) => ComCall(62, this, 'int64', token)
NavigateWithWebResourceRequest(request) => ComCall(63, this, 'ptr', request)
add_DOMContentLoaded(eventHandler) => (ComCall(64, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_DOMContentLoaded(token) => ComCall(65, this, 'int64', token)
CookieManager => (ComCall(66, this, 'ptr*', cookieManager := WebView2.CookieManager()), cookieManager)
Environment => (ComCall(67, this, 'ptr*', environment := WebView2.Environment()), environment)
static IID_3 := '{A0D6DF20-3B92-416D-AA0C-437A9C727857}'
TrySuspendAsync() => (ComCall(68, this, 'ptr', WebView2.AsyncHandler(&p, Integer)), p)
Resume() => ComCall(69, this)
IsSuspended => (ComCall(70, this, 'int*', &isSuspended := 0), isSuspended)
SetVirtualHostNameToFolderMapping(hostName, folderPath, accessKind) => ComCall(71, this, 'wstr', hostName, 'wstr', folderPath, 'int', accessKind)
ClearVirtualHostNameToFolderMapping(hostName) => ComCall(72, this, 'wstr', hostName)
static IID_4 := '{20d02d59-6df2-42dc-bd06-f98a694b1302}'
add_FrameCreated(eventHandler) => (ComCall(73, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_FrameCreated(token) => ComCall(74, this, 'int64', token)
add_DownloadStarting(eventHandler) => (ComCall(75, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_DownloadStarting(token) => ComCall(76, this, 'int64', token)
static IID_5 := '{bedb11b8-d63c-11eb-b8bc-0242ac130003}'
add_ClientCertificateRequested(eventHandler) => (ComCall(77, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ClientCertificateRequested(token) => ComCall(78, this, 'int64', token)
static IID_6 := '{499aadac-d92c-4589-8a75-111bfc167795}'
OpenTaskManagerWindow() => ComCall(79, this)
static IID_7 := '{79c24d83-09a3-45ae-9418-487f32a58740}'
PrintToPdfAsync(resultFilePath, printSettings) => (ComCall(80, this, 'wstr', resultFilePath, 'ptr', printSettings, 'ptr', WebView2.AsyncHandler(&p, Integer)), p)
static IID_8 := '{E9632730-6E1E-43AB-B7B8-7B2C9E62E094}'
add_IsMutedChanged(eventHandler) => (ComCall(81, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_IsMutedChanged(token) => ComCall(82, this, 'int64', token)
IsMuted {
get => (ComCall(83, this, 'int*', &value := 0), value)
set => ComCall(84, this, 'int', Value)
}
add_IsDocumentPlayingAudioChanged(eventHandler) => (ComCall(85, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_IsDocumentPlayingAudioChanged(token) => ComCall(86, this, 'int64', token)
IsDocumentPlayingAudio => (ComCall(87, this, 'int*', &value := 0), value)
static IID_9 := '{4d7b2eab-9fdc-468d-b998-a9260b5ed651}'
add_IsDefaultDownloadDialogOpenChanged(eventHandler) => (ComCall(88, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_IsDefaultDownloadDialogOpenChanged(token) => ComCall(89, this, 'int64', token)
IsDefaultDownloadDialogOpen => (ComCall(90, this, 'int*', &value := 0), value)
OpenDefaultDownloadDialog() => ComCall(91, this)
CloseDefaultDownloadDialog() => ComCall(92, this)
DefaultDownloadDialogCornerAlignment {
get => (ComCall(93, this, 'int*', &value := 0), value)
set => ComCall(94, this, 'int', Value)
}
DefaultDownloadDialogMargin {
get => (ComCall(95, this, 'int64*', &value := 0), value)
set => ComCall(96, this, 'int64', Value)
}
static IID_10 := '{b1690564-6f5a-4983-8e48-31d1143fecdb}'
add_BasicAuthenticationRequested(eventHandler) => (ComCall(97, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_BasicAuthenticationRequested(token) => ComCall(98, this, 'int64', token)
static IID_11 := '{0be78e56-c193-4051-b943-23b460c08bdb}'
CallDevToolsProtocolMethodForSessionAsync(sessionId, methodName, parametersAsJson) => (ComCall(99, this, 'wstr', sessionId, 'wstr', methodName, 'wstr', parametersAsJson, 'ptr', WebView2.AsyncHandler(&p, StrGet)), p)
add_ContextMenuRequested(eventHandler) => (ComCall(100, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ContextMenuRequested(token) => ComCall(101, this, 'int64', token)
static IID_12 := '{35D69927-BCFA-4566-9349-6B3E0D154CAC}'
add_StatusBarTextChanged(eventHandler) => (ComCall(102, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_StatusBarTextChanged(token) => ComCall(103, this, 'int64', token)
StatusBarText => (ComCall(104, this, 'ptr*', &value := 0), CoTaskMem_String(value))
static IID_13 := '{F75F09A8-667E-4983-88D6-C8773F315E84}'
Profile => (ComCall(105, this, 'ptr*', value := WebView2.Profile()), value)
static IID_14 := '{6DAA4F10-4A90-4753-8898-77C5DF534165}'
add_ServerCertificateErrorDetected(eventHandler) => (ComCall(106, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ServerCertificateErrorDetected(token) => ComCall(107, this, 'int64', token)
ClearServerCertificateErrorActionsAsync() => (ComCall(108, this, 'ptr', WebView2.AsyncHandler(&p)), p)
static IID_15 := '{517B2D1D-7DAE-4A66-A4F4-10352FFB9518}'
add_FaviconChanged(eventHandler) => (ComCall(109, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_FaviconChanged(token) => ComCall(110, this, 'int64', token)
FaviconUri => (ComCall(111, this, 'ptr*', &value := 0), CoTaskMem_String(value))
GetFaviconAsync(format) => (ComCall(112, this, 'int', format, 'ptr', WebView2.AsyncHandler(&p, WebView2.Stream)), p)
static IID_16 := '{0EB34DC9-9F91-41E1-8639-95CD5943906B}'
PrintAsync(printSettings) => (ComCall(113, this, 'ptr', printSettings, 'ptr', WebView2.AsyncHandler(&p, Integer)), p)
ShowPrintUI(printDialogKind) => ComCall(114, this, 'int', printDialogKind)
PrintToPdfStreamAsync(printSettings) => (ComCall(115, this, 'ptr', printSettings, 'ptr', WebView2.AsyncHandler(&p, WebView2.Stream)), p)
static IID_17 := '{702E75D4-FD44-434D-9D70-1A68A6B1192A}'
PostSharedBufferToScript(sharedBuffer, access, additionalDataAsJson) => ComCall(116, this, 'ptr', sharedBuffer, 'int', access, 'wstr', additionalDataAsJson)
static IID_18 := '{7A626017-28BE-49B2-B865-3BA2B3522D90}'
add_LaunchingExternalUriScheme(eventHandler) => (ComCall(117, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_LaunchingExternalUriScheme(token) => ComCall(118, this, 'int64', token)
static IID_19 := '{6921F954-79B0-437F-A997-C85811897C68}'
MemoryUsageTargetLevel {
get => (ComCall(119, this, 'int*', &level := 0), level)
set => ComCall(120, this, 'int', Value)
}
static IID_20 := '{b4bc1926-7305-11ee-b962-0242ac120002}'
FrameId => (ComCall(121, this, 'uint*', &id := 0), id)
static IID_21 := '{c4980dea-587b-43b9-8143-3ef3bf552d95}'
ExecuteScriptWithResultAsync(javaScript) => (ComCall(122, this, 'wstr', javaScript, 'ptr', WebView2.AsyncHandler(&p, WebView2.ExecuteScriptResult)), p)
static IID_22 := '{DB75DFC7-A857-4632-A398-6969DDE26C0A}'
AddWebResourceRequestedFilterWithRequestSourceKinds(uri, resourceContext, requestSourceKinds) => ComCall(123, this, 'wstr', uri, 'int', resourceContext, 'int', requestSourceKinds)
RemoveWebResourceRequestedFilterWithRequestSourceKinds(uri, resourceContext, requestSourceKinds) => ComCall(124, this, 'wstr', uri, 'int', resourceContext, 'int', requestSourceKinds)
static IID_23 := '{508f0db5-90c4-5872-90a7-267a91377502}'
PostWebMessageAsJsonWithAdditionalObjects(webMessageAsJson, additionalObjects) => ComCall(125, this, 'wstr', webMessageAsJson, 'ptr', additionalObjects)
static IID_24 := '{39a7ad55-4287-5cc1-88a1-c6f458593824}'
add_NotificationReceived(eventHandler) => (ComCall(126, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_NotificationReceived(token) => ComCall(127, this, 'int64', token)
static IID_25 := '{b5a86092-df50-5b4f-a17b-6c8f8b40b771}'
add_SaveAsUIShowing(eventHandler) => (ComCall(128, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_SaveAsUIShowing(token) => ComCall(129, this, 'int64', token)
ShowSaveAsUIAsync() => (ComCall(130, this, 'ptr', WebView2.AsyncHandler(&p, Integer)), p)
static IID_26 := '{806268b8-f897-5685-88e5-c45fca0b1a48}'
add_SaveFileSecurityCheckStarting(eventHandler) => (ComCall(131, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_SaveFileSecurityCheckStarting(token) => ComCall(132, this, 'int64', token)
static IID_27 := '{00fbe33b-8c07-517c-aa23-0ddd4b5f6fa0}'
add_ScreenCaptureStarting(eventHandler) => (ComCall(133, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ScreenCaptureStarting(token) => ComCall(134, this, 'int64', token)
}
class ClientCertificate extends WebView2.Base {
static IID := '{e7188076-bcc3-11eb-8529-0242ac130003}'
Subject => (ComCall(3, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Issuer => (ComCall(4, this, 'ptr*', &value := 0), CoTaskMem_String(value))
ValidFrom => (ComCall(5, this, 'double*', &value := 0), value)
ValidTo => (ComCall(6, this, 'double*', &value := 0), value)
DerEncodedSerialNumber => (ComCall(7, this, 'ptr*', &value := 0), CoTaskMem_String(value))
DisplayName => (ComCall(8, this, 'ptr*', &value := 0), CoTaskMem_String(value))
ToPemEncoding() => (ComCall(9, this, 'ptr*', &pemEncodedData := 0), CoTaskMem_String(pemEncodedData))
PemEncodedIssuerCertificateChain => (ComCall(10, this, 'ptr*', value := WebView2.StringCollection()), value)
Kind => (ComCall(11, this, 'int*', &value := 0), value)
}
class CustomSchemeRegistration extends Buffer {
static IID := '{d60ac92c-37a6-4b26-a39e-95cfe59047bb}'
__New(SchemeName, AllowedOrigins, TreatAsSecure := false, HasAuthorityComponent := false) {
super.__New(11 * A_PtrSize)
p_this := ObjPtr(this), p_unk := this.Ptr + A_PtrSize
p := NumPut('ptr', p_unk, this), fnptrs := []
this.DefineProp('__Delete', { call: __Delete })
for cb in [
QueryInterface, AddRef, Release,
get_SchemeName, get_TreatAsSecure, put_xxx,
GetAllowedOrigins, SetAllowedOrigins,
get_HasAuthorityComponent, put_xxx
]
p := NumPut('ptr', _ := CallbackCreate(cb), p), fnptrs.Push(_)
QueryInterface(this, riid, ppvObject) {
DllCall("ole32.dll\StringFromGUID2", "ptr", riid, "ptr", buf := Buffer(78), "int", 39)
iid := StrGet(buf)
if iid = '{d60ac92c-37a6-4b26-a39e-95cfe59047bb}' {
ObjAddRef(p_this), NumPut('ptr', p_unk, ppvObject)
return 0
}
NumPut('ptr', 0, ppvObject)
return 0x80004002
}
AddRef(this) => ObjAddRef(p_this)
Release(this) => ObjRelease(p_this)
put_xxx(this, value) => 0
get_SchemeName(this, pvalue) {
p := DllCall('ole32\CoTaskMemAlloc', 'uptr', s := StrLen(SchemeName) * 2 + 2, 'ptr')
DllCall('RtlMoveMemory', 'ptr', p, 'ptr', StrPtr(SchemeName), 'uptr', s)
return (NumPut('ptr', p, pvalue), 0)
}
get_TreatAsSecure(this, pvalue) => (NumPut('int', TreatAsSecure, pvalue), 0)
get_HasAuthorityComponent(this, pvalue) => (NumPut('int', HasAuthorityComponent, pvalue), 0)
GetAllowedOrigins(this, pallowedOriginsCount, pallowedOrigins) {
local l, p, p, ps
NumPut('uint', l := AllowedOrigins.Length, pallowedOriginsCount)
if l {
p := p := DllCall('ole32\CoTaskMemAlloc', 'uptr', l * A_PtrSize, 'ptr')
for origin in AllowedOrigins {
ps := DllCall('ole32\CoTaskMemAlloc', 'uptr', s := StrLen(origin) * 2 + 2, 'ptr')
DllCall('RtlMoveMemory', 'ptr', ps, 'ptr', StrPtr(origin), 'uptr', s)
p := NumPut('ptr', ps, p)
}
} else p := 0
NumPut('ptr', p, pallowedOrigins)
return 0
}
SetAllowedOrigins(this, allowedOriginsCount, pallowedOrigins) {
AllowedOrigins := []
loop allowedOriginsCount
AllowedOrigins.Push(StrGet(NumGet(pallowedOrigins, (A_Index - 1) * A_PtrSize, 'ptr')))
return 0
}
__Delete(*) {
for ptr in fnptrs
CallbackFree(ptr)
}
}
}
class ClientCertificateCollection extends WebView2.List {
static IID := '{ef5674d2-bcc3-11eb-8529-0242ac130003}'
Count => (ComCall(3, this, 'uint*', &value := 0), value)
GetValueAtIndex(index) => (ComCall(4, this, 'uint', index, 'ptr*', certificate := WebView2.ClientCertificate()), certificate)
}
class ClientCertificateRequestedEventArgs extends WebView2.Base {
static IID := '{bc59db28-bcc3-11eb-8529-0242ac130003}'
Host => (ComCall(3, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Port => (ComCall(4, this, 'int*', &value := 0), value)
IsProxy => (ComCall(5, this, 'int*', &value := 0), value)
AllowedCertificateAuthorities => (ComCall(6, this, 'ptr*', value := WebView2.StringCollection()), value)
MutuallyTrustedCertificates => (ComCall(7, this, 'ptr*', value := WebView2.ClientCertificateCollection()), value)
SelectedCertificate {
get => (ComCall(8, this, 'ptr*', value := WebView2.ClientCertificate()), value)
set => ComCall(9, this, 'ptr', Value)
}
Cancel {
get => (ComCall(10, this, 'int*', &value := 0), value)
set => ComCall(11, this, 'int', Value)
}
Handled {
get => (ComCall(12, this, 'int*', &value := 0), value)
set => ComCall(13, this, 'int', Value)
}
GetDeferral() => (ComCall(14, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
}
class DOMContentLoadedEventArgs extends WebView2.Base {
static IID := '{16B1E21A-C503-44F2-84C9-70ABA5031283}'
NavigationId => (ComCall(3, this, 'int64*', &navigationId := 0), navigationId)
}
class Deferral extends WebView2.Base {
static IID := '{c10e7f7b-b585-46f0-a623-8befbf3e4ee0}'
Complete() => ComCall(3, this)
}
class DevToolsProtocolEventReceivedEventArgs extends WebView2.Base {
static IID := '{653c2959-bb3a-4377-8632-b58ada4e66c4}'
ParameterObjectAsJson => (ComCall(3, this, 'ptr*', &parameterObjectAsJson := 0), CoTaskMem_String(parameterObjectAsJson))
static IID_2 := '{2DC4959D-1494-4393-95BA-BEA4CB9EBD1B}'
SessionId => (ComCall(4, this, 'ptr*', &sessionId := 0), CoTaskMem_String(sessionId))
}
class DevToolsProtocolEventReceiver extends WebView2.Base {
static IID := '{b32ca51a-8371-45e9-9317-af021d080367}'
add_DevToolsProtocolEventReceived(eventHandler) => (ComCall(3, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_DevToolsProtocolEventReceived(token) => ComCall(4, this, 'int64', token)
}
class DownloadOperation extends WebView2.Base {
static IID := '{3d6b6cf2-afe1-44c7-a995-c65117714336}'
add_BytesReceivedChanged(eventHandler) => (ComCall(3, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_BytesReceivedChanged(token) => ComCall(4, this, 'int64', token)
add_EstimatedEndTimeChanged(eventHandler) => (ComCall(5, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_EstimatedEndTimeChanged(token) => ComCall(6, this, 'int64', token)
add_StateChanged(eventHandler) => (ComCall(7, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_StateChanged(token) => ComCall(8, this, 'int64', token)
Uri => (ComCall(9, this, 'ptr*', &uri := 0), CoTaskMem_String(uri))
ContentDisposition => (ComCall(10, this, 'ptr*', &contentDisposition := 0), CoTaskMem_String(contentDisposition))
MimeType => (ComCall(11, this, 'ptr*', &mimeType := 0), CoTaskMem_String(mimeType))
TotalBytesToReceive => (ComCall(12, this, 'int64*', &totalBytesToReceive := 0), totalBytesToReceive)
BytesReceived => (ComCall(13, this, 'int64*', &bytesReceived := 0), bytesReceived)
EstimatedEndTime => (ComCall(14, this, 'ptr*', &estimatedEndTime := 0), CoTaskMem_String(estimatedEndTime))
ResultFilePath => (ComCall(15, this, 'ptr*', &resultFilePath := 0), CoTaskMem_String(resultFilePath))
State => (ComCall(16, this, 'int*', &downloadState := 0), downloadState)
InterruptReason => (ComCall(17, this, 'int*', &interruptReason := 0), interruptReason)
Cancel() => ComCall(18, this)
Pause() => ComCall(19, this)
Resume() => ComCall(20, this)
CanResume => (ComCall(21, this, 'int*', &canResume := 0), canResume)
}
class DownloadStartingEventArgs extends WebView2.Base {
static IID := '{e99bbe21-43e9-4544-a732-282764eafa60}'
DownloadOperation => (ComCall(3, this, 'ptr*', downloadOperation := WebView2.DownloadOperation()), downloadOperation)
Cancel {
get => (ComCall(4, this, 'int*', &cancel := 0), cancel)
set => ComCall(5, this, 'int', Value)
}
ResultFilePath {
get => (ComCall(6, this, 'ptr*', &resultFilePath := 0), CoTaskMem_String(resultFilePath))
set => ComCall(7, this, 'wstr', Value)
}
Handled {
get => (ComCall(8, this, 'int*', &handled := 0), handled)
set => ComCall(9, this, 'int', Value)
}
GetDeferral() => (ComCall(10, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
}
class Environment extends WebView2.Base {
static IID := '{b96d755e-0319-4e92-a296-23436f46a1fc}'
CreateCoreWebView2ControllerAsync(parentWindow) => (ComCall(3, this, 'ptr', parentWindow, 'ptr', WebView2.AsyncHandler(&p, WebView2.Controller)), p.then(r => r.Fill()))
CreateWebResourceResponse(content, statusCode, reasonPhrase, headers) => (ComCall(4, this, 'ptr', content, 'int', statusCode, 'wstr', reasonPhrase, 'wstr', headers, 'ptr*', response := WebView2.WebResourceResponse()), response)
BrowserVersionString => (ComCall(5, this, 'ptr*', &versionInfo := 0), CoTaskMem_String(versionInfo))
add_NewBrowserVersionAvailable(eventHandler) => (ComCall(6, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_NewBrowserVersionAvailable(token) => ComCall(7, this, 'int64', token)
static IID_2 := '{41F3632B-5EF4-404F-AD82-2D606C5A9A21}'
CreateWebResourceRequest(uri, method, postData, headers) => (ComCall(8, this, 'wstr', uri, 'wstr', method, 'ptr', postData, 'wstr', headers, 'ptr*', request := WebView2.WebResourceRequest()), request)
static IID_3 := '{80a22ae3-be7c-4ce2-afe1-5a50056cdeeb}'
CreateCoreWebView2CompositionControllerAsync(parentWindow) => (ComCall(9, this, 'ptr', parentWindow, 'ptr', WebView2.AsyncHandler(&p, WebView2.CompositionController)), p)
CreateCoreWebView2PointerInfo() => (ComCall(10, this, 'ptr*', pointerInfo := WebView2.PointerInfo()), pointerInfo)
static IID_4 := '{20944379-6dcf-41d6-a0a0-abc0fc50de0d}'
GetAutomationProviderForWindow(hwnd) => (ComCall(11, this, 'ptr', hwnd, 'ptr*', &provider := 0), ComValue(0xd, provider))
static IID_5 := '{319e423d-e0d7-4b8d-9254-ae9475de9b17}'
add_BrowserProcessExited(eventHandler) => (ComCall(12, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_BrowserProcessExited(token) => ComCall(13, this, 'int64', token)
static IID_6 := '{e59ee362-acbd-4857-9a8e-d3644d9459a9}'
CreatePrintSettings() => (ComCall(14, this, 'ptr*', printSettings := WebView2.PrintSettings()), printSettings)
static IID_7 := '{43C22296-3BBD-43A4-9C00-5C0DF6DD29A2}'
UserDataFolder => (ComCall(15, this, 'ptr*', &value := 0), CoTaskMem_String(value))
static IID_8 := '{D6EB91DD-C3D2-45E5-BD29-6DC2BC4DE9CF}'
add_ProcessInfosChanged(eventHandler) => (ComCall(16, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ProcessInfosChanged(token) => ComCall(17, this, 'int64', token)
GetProcessInfos() => (ComCall(18, this, 'ptr*', value := WebView2.ProcessInfoCollection()), value)
static IID_9 := '{f06f41bf-4b5a-49d8-b9f6-fa16cd29f274}'
CreateContextMenuItem(label, iconStream, kind) => (ComCall(19, this, 'wstr', label, 'ptr', iconStream, 'int', kind, 'ptr*', item := WebView2.ContextMenuItem()), item)
static IID_10 := '{ee0eb9df-6f12-46ce-b53f-3f47b9c928e0}'
CreateCoreWebView2ControllerOptions() => (ComCall(20, this, 'ptr*', options := WebView2.ControllerOptions()), options)
CreateCoreWebView2ControllerWithOptionsAsync(parentWindow, options) => (ComCall(21, this, 'ptr', parentWindow, 'ptr', options, 'ptr', WebView2.AsyncHandler(&p, WebView2.Controller)), p.then(r => r.Fill()))
CreateCoreWebView2CompositionControllerWithOptionsAsync(parentWindow, options) => (ComCall(22, this, 'ptr', parentWindow, 'ptr', options, 'ptr', WebView2.AsyncHandler(&p, WebView2.CompositionController)), p)
static IID_11 := '{F0913DC6-A0EC-42EF-9805-91DFF3A2966A}'
FailureReportFolderPath => (ComCall(23, this, 'ptr*', &value := 0), CoTaskMem_String(value))
static IID_12 := '{F503DB9B-739F-48DD-B151-FDFCF253F54E}'
CreateSharedBuffer(size) => (ComCall(24, this, 'uint64', size, 'ptr*', shared_buffer := WebView2.SharedBuffer()), shared_buffer)
static IID_13 := '{af641f58-72b2-11ee-b962-0242ac120002}'
GetProcessExtendedInfosAsync() => (ComCall(25, this, 'ptr', WebView2.AsyncHandler(&p, WebView2.ProcessExtendedInfoCollection)), p)
static IID_14 := 'a5e9fad9-c875-59da-9bd7-473aa5ca1cef'
CreateWebFileSystemFileHandle(path, permission) => ComCall(26, this, 'wstr', path, 'int', permission, 'ptr*', value := WebView2.FileSystemHandle(), value)
CreateWebFileSystemDirectoryHandle(path, permission) => ComCall(27, this, 'wstr', path, 'int', permission, 'ptr*', value := WebView2.FileSystemHandle(), value)
CreateObjectCollection(objects) {
items := Buffer(A_PtrSize * len := objects.Length), p := items.Ptr
for it in objects
p := NumPut('ptr', it.Ptr, p)
ComCall(28, this, 'uint', len, 'ptr', items, 'ptr*', objectCollection := WebView2.ObjectCollection())
return objectCollection
}
}
class EnvironmentOptions extends Buffer {
__New(opts) {
cbs := [
QueryInterface, AddRef, Release,
get_xxx_str.Bind('AdditionalBrowserArguments'), put_xxx,
get_xxx_str.Bind('Language'), put_xxx,
get_xxx_str.Bind('TargetCompatibleBrowserVersion'), put_xxx,
get_xxx_int.Bind('AllowSingleSignOnUsingOSPrimaryAccount'), put_xxx,
QueryInterface, AddRef, Release,
get_xxx_int.Bind('ExclusiveUserDataFolderAccess'), put_xxx,
QueryInterface, AddRef, Release,
get_xxx_int.Bind('IsCustomCrashReportingEnabled'), put_xxx,
QueryInterface, AddRef, Release,
GetCustomSchemeRegistrations, SetCustomSchemeRegistrations,
QueryInterface, AddRef, Release,
get_xxx_int.Bind('EnableTrackingPrevention'), put_xxx,
QueryInterface, AddRef, Release,
get_xxx_int.Bind('AreBrowserExtensionsEnabled'), put_xxx,
QueryInterface, AddRef, Release,
get_xxx_int.Bind('ChannelSearchKind'), put_xxx,
get_xxx_int.Bind('ReleaseChannels'), put_xxx,
QueryInterface, AddRef, Release,
get_xxx_int.Bind('ScrollBarStyle'), put_xxx,
]
n := 8, i := 0
super.__New((n + cbs.Length) * A_PtrSize)
p_this := ObjPtr(this), p_unk := this.Ptr, p := p_unk + n * A_PtrSize
mp := Map(), fnptrs := [], this.DefineProp('__Delete', { call: __Delete })
for cb in cbs {
if cb == QueryInterface
NumPut('ptr', p, this, (i++) * A_PtrSize)
p := NumPut('ptr', mp.Get(cb, 0) || mp[cb] := CallbackCreate(cb, , cb.MinParams || 2), p)
}
for _, p in mp
fnptrs.Push(p)
QueryInterface(this, riid, ppvObject) {
static iids := Map(
'{2FDE08A8-1E9A-4766-8C05-95A9CEB9D1C5}', 0,
'{FF85C98A-1BA7-4A6B-90C8-2B752C89E9E2}', 1,
'{4A5C436E-A9E3-4A2E-89C3-910D3513F5CC}', 2,
'{AC52D13F-0D38-475A-9DCA-876580D6793E}', 3,
'{0AE35D64-C47F-4464-814E-259C345D1501}', 4,
'{57D29CC3-C84F-42A0-B0E2-EFFBD5E179DE}', 5,
'{C48D539F-E39F-441C-AE68-1F66E570BDC5}', 6,
'{7c7ecf51-e918-5caf-853c-e9a2bcc27775}', 7,
)
DllCall("ole32.dll\StringFromGUID2", "ptr", riid, "ptr", buf := Buffer(78), "int", 39)
if (index := iids.Get(iid := StrUpper(StrGet(buf)), -1)) >= 0 {
ObjAddRef(p_this)
NumPut('ptr', p_unk + index * A_PtrSize, ppvObject)
return 0
}
NumPut('ptr', 0, ppvObject)
return 0x80004002
}
AddRef(this) => ObjAddRef(p_this)
Release(this) => ObjRelease(p_this)
put_xxx(this, value) => 0
get_xxx_str(prop, this, pvalue) {
if opts.HasOwnProp(prop) {
p := DllCall('ole32\CoTaskMemAlloc', 'uptr', s := StrLen(v := opts.%prop%) * 2 + 2, 'ptr')
DllCall('RtlMoveMemory', 'ptr', p, 'ptr', StrPtr(v), 'uptr', s)
} else p := 0
return (NumPut('ptr', p, pvalue), 0)
}
get_xxx_int(prop, this, pvalue) {
if opts.HasOwnProp(prop)
v := opts.%prop%
else switch prop {
case 'EnableTrackingPrevention': v := true
case 'ReleaseChannels': v := 15
default: v := 0
}
return (NumPut('int', v, pvalue), 0)
}
GetCustomSchemeRegistrations(this, pcount, pschemeRegistrations) {
if opts.HasOwnProp('CustomSchemeRegistrations') && (csrs := opts.CustomSchemeRegistrations).Length {
NumPut('uint', csrs.Length, pcount)
NumPut('ptr', p := DllCall('ole32\CoTaskMemAlloc', 'uptr', csrs.Length * A_PtrSize, 'ptr'), pschemeRegistrations)
for csr in csrs
ObjPtrAddRef(csr), p := NumPut('ptr', csr.Ptr, p)
} else NumPut('uint', 0, pcount), NumPut('ptr', 0, pschemeRegistrations)
return 0
}
SetCustomSchemeRegistrations(this, count, schemeRegistrations) => 0
__Delete(*) {
for ptr in fnptrs
CallbackFree(ptr)
}
}
}
class ExecuteScriptResult extends WebView2.Base {
static IID := '{0CE15963-3698-4DF7-9399-71ED6CDD8C9F}'
Succeeded => (ComCall(3, this, 'int*', &value := 0), value)
ResultAsJson => (ComCall(4, this, 'ptr*', &jsonResult := 0), CoTaskMem_String(jsonResult))
TryGetResultAsString(&resultIsString?) => (ComCall(5, this, 'ptr*', &result := 0, 'int*', &resultIsString := 0), CoTaskMem_String(result))
Exception => (ComCall(6, this, 'ptr*', exception := WebView2.ScriptException()), exception)
}
class File extends WebView2.Base {
static IID := '{f2c19559-6bc1-4583-a757-90021be9afec}'
Path => (ComCall(3, this, 'ptr*', &path := 0), CoTaskMem_String(path))
}
class FileSystemHandle extends WebView2.Base {
static IID := '{c65100ac-0de2-5551-a362-23d9bd1d0e1f}'
Kind => (ComCall(3, this, 'int*', &value := 0), value)
Path => (ComCall(4, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Permission => (ComCall(5, this, 'int*', &value := 0), value)
}
class Frame extends WebView2.Base {
static IID := '{f1131a5e-9ba9-11eb-a8b3-0242ac130003}'
Name => (ComCall(3, this, 'ptr*', &name := 0), CoTaskMem_String(name))
add_NameChanged(eventHandler) => (ComCall(4, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_NameChanged(token) => ComCall(5, this, 'int64', token)
AddHostObjectToScriptWithOrigins(name, object, originsArr*) {
if originsCount := originsArr.Length {
p := (origins := Buffer(originsCount * A_PtrSize)).Ptr
loop originsCount
p := NumPut('ptr', StrPtr(originsArr[A_Index]), p)
}
ComCall(6, this, 'wstr', name, 'ptr', ComVar(object), 'uint', originsCount, 'ptr', origins)
}
RemoveHostObjectFromScript(name) => ComCall(7, this, 'wstr', name)
add_Destroyed(eventHandler) => (ComCall(8, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_Destroyed(token) => ComCall(9, this, 'int64', token)
IsDestroyed() => (ComCall(10, this, 'int*', &destroyed := 0), destroyed)
static IID_2 := '{7a6a5834-d185-4dbf-b63f-4a9bc43107d4}'
add_NavigationStarting(eventHandler) => (ComCall(11, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_NavigationStarting(token) => ComCall(12, this, 'int64', token)
add_ContentLoading(eventHandler) => (ComCall(13, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ContentLoading(token) => ComCall(14, this, 'int64', token)
add_NavigationCompleted(eventHandler) => (ComCall(15, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_NavigationCompleted(token) => ComCall(16, this, 'int64', token)
add_DOMContentLoaded(eventHandler) => (ComCall(17, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_DOMContentLoaded(token) => ComCall(18, this, 'int64', token)
ExecuteScriptAsync(javaScript) => (ComCall(19, this, 'wstr', javaScript, 'ptr', WebView2.AsyncHandler(&p, StrGet)), p)
PostWebMessageAsJson(webMessageAsJson) => ComCall(20, this, 'wstr', webMessageAsJson)
PostWebMessageAsString(webMessageAsString) => ComCall(21, this, 'wstr', webMessageAsString)
add_WebMessageReceived(eventHandler) => (ComCall(22, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_WebMessageReceived(token) => ComCall(23, this, 'int64', token)
static IID_3 := '{b50d82cc-cc28-481d-9614-cb048895e6a0}'
add_PermissionRequested(eventHandler) => (ComCall(24, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_PermissionRequested(token) => ComCall(25, this, 'int64', token)
static IID_4 := '{188782DC-92AA-4732-AB3C-FCC59F6F68B9}'
PostSharedBufferToScript(sharedBuffer, access, additionalDataAsJson) => ComCall(26, this, 'ptr', sharedBuffer, 'int', access, 'wstr', additionalDataAsJson)
static IID_5 := '{99d199c4-7305-11ee-b962-0242ac120002}'
FrameId => (ComCall(27, this, 'uint*', &id := 0), id)
static IID_6 := '{0de611fd-31e9-5ddc-9d71-95eda26eff32}'
add_ScreenCaptureStarting(eventHandler) => (ComCall(28, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_ScreenCaptureStarting(token) => ComCall(29, this, 'int64', token)
}
class FrameCreatedEventArgs extends WebView2.Base {
static IID := '{4d6e7b5e-9baa-11eb-a8b3-0242ac130003}'
Frame => (ComCall(3, this, 'ptr*', frame := WebView2.Frame()), frame)
}
class FrameInfo extends WebView2.Base {
static IID := '{da86b8a1-bdf3-4f11-9955-528cefa59727}'
Name => (ComCall(3, this, 'ptr*', &name := 0), CoTaskMem_String(name))
Source => (ComCall(4, this, 'ptr*', &source := 0), CoTaskMem_String(source))
static IID_2 := this.DefaultIID := '{56f85cfa-72c4-11ee-b962-0242ac120002}'
ParentFrameInfo => (ComCall(5, this, 'ptr*', frameInfo := WebView2.FrameInfo()), frameInfo)
FrameId => (ComCall(6, this, 'uint*', &id := 0), id)
FrameKind => (ComCall(7, this, 'uint*', &kind := 0), kind)
}
class FrameInfoCollection extends WebView2.Base {
static IID := '{8f834154-d38e-4d90-affb-6800a7272839}'
GetIterator() => (ComCall(3, this, 'ptr*', iterator := WebView2.FrameInfoCollectionIterator()), iterator)
}
class FrameInfoCollectionIterator extends WebView2.Base {
static IID := '{1bf89e2d-1b2b-4629-b28f-05099b41bb03}'
HasCurrent => (ComCall(3, this, 'int*', &hasCurrent := 0), hasCurrent)
GetCurrent() => (ComCall(4, this, 'ptr*', frameInfo := WebView2.FrameInfo()), frameInfo)
MoveNext() => (ComCall(5, this, 'int*', &hasNext := 0), hasNext)
__Enum(n) => (&fi, *) => this.HasCurrent && (fi := this.GetCurrent(), this.MoveNext(), true)
}
class Handler extends Buffer {
static Call(invoke, numParams := 3) {
static pfns := [CallbackCreate(QueryInterface), CallbackCreate(AddRef), CallbackCreate(Release)]
.DefineProp('__Delete', { call: __Delete })
if HasMethod(invoke) {
handler := super(6 * A_PtrSize)
NumPut('ptr', handler.Ptr + 2 * A_PtrSize, 'ptr', ObjPtr(handler),
'ptr', pfns[1], 'ptr', pfns[2], 'ptr', pfns[3],
'ptr', CallbackCreate(invoke, , numParams), handler)
handler.__Delete := (this) => CallbackFree(NumGet(this, 5 * A_PtrSize, 'ptr'))
return handler
}
return invoke
QueryInterface(interface, riid, ppvObject) => 0x80004002
AddRef(this) => ObjAddRef(NumGet(this, A_PtrSize, 'ptr'))
Release(this) => ObjRelease(NumGet(this, A_PtrSize, 'ptr'))
__Delete(this) {
for p in this
CallbackFree(p)
}
}
}
class HttpHeadersCollectionIterator extends WebView2.Base {
static IID := '{0702fc30-f43b-47bb-ab52-a42cb552ad9f}'
GetCurrentHeader(&name, &value) {
ComCall(3, this, 'ptr*', &name := 0, 'ptr*', &value := 0)
name := CoTaskMem_String(name), value := CoTaskMem_String(value)
}
HasCurrentHeader => (ComCall(4, this, 'int*', &hasCurrent := 0), hasCurrent)
MoveNext() => (ComCall(5, this, 'int*', &hasNext := 0), hasNext)
__Enum(n) => (&name, &value, *) => this.HasCurrentHeader && (this.GetCurrentHeader(&name, &value), this.MoveNext(), true)
}
class HttpRequestHeaders extends WebView2.Base {
static IID := '{e86cac0e-5523-465c-b536-8fb9fc8c8c60}'
GetHeader(name) => (ComCall(3, this, 'wstr', name, 'ptr*', &value := 0), CoTaskMem_String(value))
GetHeaders(name) => (ComCall(4, this, 'wstr', name, 'ptr*', iterator := WebView2.HttpHeadersCollectionIterator()), iterator)
RetVal(name) => (ComCall(5, this, 'wstr', name, 'int*', &RetVal := 0), RetVal)
SetHeader(name, value) => ComCall(6, this, 'wstr', name, 'wstr', value)
RemoveHeader(name) => ComCall(7, this, 'wstr', name)
GetIterator() => (ComCall(8, this, 'ptr*', iterator := WebView2.HttpHeadersCollectionIterator()), iterator)
}
class HttpResponseHeaders extends WebView2.Base {
static IID := '{03c5ff5a-9b45-4a88-881c-89a9f328619c}'
AppendHeader(name, value) => ComCall(3, this, 'wstr', name, 'wstr', value)
RetVal(name) => (ComCall(4, this, 'wstr', name, 'int*', &RetVal := 0), RetVal)
GetHeader(name) => (ComCall(5, this, 'wstr', name, 'ptr*', &value := 0), CoTaskMem_String(value))
GetHeaders(name) => (ComCall(6, this, 'wstr', name, 'ptr*', iterator := WebView2.HttpHeadersCollectionIterator()), iterator)
GetIterator() => (ComCall(7, this, 'ptr*', iterator := WebView2.HttpHeadersCollectionIterator()), iterator)
}
class LaunchingExternalUriSchemeEventArgs extends WebView2.Base {
static IID := '{07D1A6C3-7175-4BA1-9306-E593CA07E46C}'
Uri => (ComCall(3, this, 'ptr*', value := 0), CoTaskMem_String(value))
InitiatingOrigin => (ComCall(4, this, 'ptr*', value := 0), CoTaskMem_String(value))
IsUserInitiated => (ComCall(5, this, 'int*', &value := 0), value)
Cancel {
get => (ComCall(6, this, 'int*', &value := 0), value)
set => ComCall(7, this, 'int', Value)
}
GetDeferral() => (ComCall(8, this, 'ptr*', value := WebView2.Deferral()), value)
}
class MoveFocusRequestedEventArgs extends WebView2.Base {
static IID := '{2d6aa13b-3839-4a15-92fc-d88b3c0d9c9d}'
Reason => (ComCall(3, this, 'int*', &reason := 0), reason)
Handled {
get => (ComCall(4, this, 'int*', &value := 0), value)
set => ComCall(5, this, 'int', Value)
}
}
class NavigationCompletedEventArgs extends WebView2.Base {
static IID := '{30d68b7d-20d9-4752-a9ca-ec8448fbb5c1}'
IsSuccess => (ComCall(3, this, 'int*', &isSuccess := 0), isSuccess)
WebErrorStatus => (ComCall(4, this, 'int*', &webErrorStatus := 0), webErrorStatus)
NavigationId => (ComCall(5, this, 'int64*', &navigationId := 0), navigationId)
static IID_2 := '{FDF8B738-EE1E-4DB2-A329-8D7D7B74D792}'
HttpStatusCode => (ComCall(6, this, 'int*', &http_status_code := 0), http_status_code)
}
class NavigationStartingEventArgs extends WebView2.Base {
static IID := '{5b495469-e119-438a-9b18-7604f25f2e49}'
Uri => (ComCall(3, this, 'ptr*', &uri := 0), CoTaskMem_String(uri))
IsUserInitiated => (ComCall(4, this, 'int*', &isUserInitiated := 0), isUserInitiated)
IsRedirected => (ComCall(5, this, 'int*', &isRedirected := 0), isRedirected)
RequestHeaders => (ComCall(6, this, 'ptr*', requestHeaders := WebView2.HttpRequestHeaders()), requestHeaders)
Cancel {
get => (ComCall(7, this, 'int*', &cancel := 0), cancel)
set => ComCall(8, this, 'int', Value)
}
NavigationId => (ComCall(9, this, 'int64*', &navigationId := 0), navigationId)
static IID_2 := '{9086BE93-91AA-472D-A7E0-579F2BA006AD}'
AdditionalAllowedFrameAncestors {
get => (ComCall(10, this, 'ptr*', &value := 0), CoTaskMem_String(value))
set => ComCall(11, this, 'wstr', Value)
}
static IID_3 := '{DDFFE494-4942-4BD2-AB73-35B8FF40E19F}'
NavigationKind => (ComCall(12, this, 'int*', &navigation_kind := 0), navigation_kind)
}
class NewWindowRequestedEventArgs extends WebView2.Base {
static IID := '{34acb11c-fc37-4418-9132-f9c21d1eafb9}'
Uri => (ComCall(3, this, 'ptr*', &uri := 0), CoTaskMem_String(uri))
NewWindow {
set => ComCall(4, this, 'ptr', Value)
get => (ComCall(5, this, 'ptr*', newWindow := WebView2.Core()), newWindow)
}
Handled {
set => ComCall(6, this, 'int', Value)
get => (ComCall(7, this, 'int*', &handled := 0), handled)
}
IsUserInitiated => (ComCall(8, this, 'int*', &isUserInitiated := 0), isUserInitiated)
GetDeferral() => (ComCall(9, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
WindowFeatures => (ComCall(10, this, 'ptr*', value := WebView2.WindowFeatures()), value)
static IID_2 := '{bbc7baed-74c6-4c92-b63a-7f5aeae03de3}'
Name => (ComCall(11, this, 'ptr*', &value := 0), CoTaskMem_String(value))
static IID_3 := '{842bed3c-6ad6-4dd9-b938-28c96667ad66}'
OriginalSourceFrameInfo => (ComCall(12, this, 'ptr*', frameInfo := WebView2.FrameInfo()), frameInfo)
}
class NonClientRegionChangedEventArgs extends WebView2.Base {
static IID := '{AB71D500-0820-4A52-809C-48DB04FF93BF}'
RegionKind => (ComCall(3, this, 'int*', &value := 0), value)
}
class Notification extends WebView2.Base {
static IID := '{B7434D98-6BC8-419D-9DA5-FB5A96D4DACD}'
add_CloseRequested(eventHandler) => (ComCall(3, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_CloseRequested(token) => ComCall(4, this, 'int64', token)
ReportShown() => ComCall(5, this)
ReportClicked() => ComCall(6, this)
ReportClosed() => ComCall(7, this)
Body => (ComCall(8, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Direction => ComCall(9, this, 'int*', &value := 0)
Language => (ComCall(10, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Tag => (ComCall(11, this, 'ptr*', &value := 0), CoTaskMem_String(value))
IconUri => (ComCall(12, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Title => (ComCall(13, this, 'ptr*', &value := 0), CoTaskMem_String(value))
BadgeUri => (ComCall(14, this, 'ptr*', &value := 0), CoTaskMem_String(value))
BodyImageUri => (ComCall(15, this, 'ptr*', &value := 0), CoTaskMem_String(value))
ShouldRenotify => (ComCall(16, this, 'int*', &value := 0), value)
RequiresInteraction => (ComCall(17, this, 'int*', &value := 0), value)
IsSilent => (ComCall(18, this, 'int*', &value := 0), value)
Timestamp => (ComCall(19, this, 'double*', &value := 0), value)
GetVibrationPattern() {
ComCall(20, this, 'uint*', &count := 0, 'ptr*', &pvi := 0)
(vibrationPattern := []).Capacity := count
loop count
vibrationPattern.Push(NumGet(pvi, 'int64')), pvi += 8
return vibrationPattern
}
}
class NotificationReceivedEventArgs extends WebView2.Base {
static IID := '{1512DD5B-5514-4F85-886E-21C3A4C9CFE6}'
SenderOrigin => (ComCall(3, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Notification => (ComCall(4, this, 'ptr*', value := WebView2.Notification()), value)
Handled {
set => ComCall(5, this, 'int', Value)
get => (ComCall(6, this, 'int*', &value := 0), value)
}
GetDeferral() => (ComCall(7, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
}
class ObjectCollection extends WebView2.ObjectCollectionView {
static IID := '{5cfec11c-25bd-4e8d-9e1a-7acdaeeec047}'
RemoveValueAtIndex(index) => ComCall(5, this, 'uint', index)
InsertValueAtIndex(index, value) => ComCall(6, this, 'uint', index, 'ptr', value)
}
class ObjectCollectionView extends WebView2.List {
static IID := '{0f36fd87-4f69-4415-98da-888f89fb9a33}'
Count => (ComCall(3, this, 'uint*', &value := 0), value)
GetValueAtIndex(index) => (ComCall(4, this, 'uint', index, 'ptr*', value := WebView2.Base()), value)
}
class PermissionRequestedEventArgs extends WebView2.Base {
static IID := '{973ae2ef-ff18-4894-8fb2-3c758f046810}'
Uri => (ComCall(3, this, 'ptr*', &uri := 0), CoTaskMem_String(uri))
PermissionKind => (ComCall(4, this, 'int*', &permissionKind := 0), permissionKind)
IsUserInitiated => (ComCall(5, this, 'int*', &isUserInitiated := 0), isUserInitiated)
State {
get => (ComCall(6, this, 'int*', &state := 0), state)
set => ComCall(7, this, 'int', Value)
}
GetDeferral() => (ComCall(8, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
static IID_2 := '{74d7127f-9de6-4200-8734-42d6fb4ff741}'
Handled {
get => (ComCall(9, this, 'int*', &handled := 0), handled)
set => ComCall(10, this, 'int', Value)
}
static IID_3 := '{e61670bc-3dce-4177-86d2-c629ae3cb6ac}'
SavesInProfile {
get => (ComCall(11, this, 'int*', &value := 0), value)
set => ComCall(12, this, 'int', Value)
}
}
class PermissionSetting extends WebView2.Base {
static IID := '{792b6eca-5576-421c-9119-74ebb3a4ffb3}'
PermissionKind => (ComCall(3, this, 'int*', &value := 0), value)
PermissionOrigin => (ComCall(4, this, 'int*', &value := 0), CoTaskMem_String(value))
PermissionState => (ComCall(5, this, 'int*', &value := 0), value)
}
class PermissionSettingCollectionView extends WebView2.List {
static IID := '{f5596f62-3de5-47b1-91e8-a4104b596b96}'
GetValueAtIndex(index) => (ComCall(3, this, 'ptr*', permissionSetting := WebView2.PermissionSetting()), permissionSetting)
Count => (ComCall(4, this, 'uint*', &value := 0), value)
}
class PointerInfo extends WebView2.Base {
static IID := '{e6995887-d10d-4f5d-9359-4ce46e4f96b9}'
PointerKind {
get => (ComCall(3, this, 'uint*', &pointerKind := 0), pointerKind)
set => ComCall(4, this, 'uint', Value)
}
PointerId {
get => (ComCall(5, this, 'uint*', &pointerId := 0), pointerId)
set => ComCall(6, this, 'uint', Value)
}
FrameId {
get => (ComCall(7, this, 'uint*', &frameId := 0), frameId)
set => ComCall(8, this, 'uint', Value)
}
PointerFlags {
get => (ComCall(9, this, 'uint*', &pointerFlags := 0), pointerFlags)
set => ComCall(10, this, 'uint', Value)
}
PointerDeviceRect {
get => (ComCall(11, this, 'ptr', pointerDeviceRect := WebView2.RECT()), pointerDeviceRect)
set => (A_PtrSize = 8 ? ComCall(12, this, 'ptr', Value) : ComCall(12, this, 'int64', NumGet(Value, 'int64'), 'int64', NumGet(Value, 8, 'int64')))
}
DisplayRect {
get => (ComCall(13, this, 'ptr', displayRect := WebView2.RECT()), displayRect)
set => (A_PtrSize = 8 ? ComCall(14, this, 'ptr', Value) : ComCall(14, this, 'int64', NumGet(Value, 'int64'), 'int64', NumGet(Value, 8, 'int64')))
}
PixelLocation {
get => (ComCall(15, this, 'int64*', &pixelLocation := 0), pixelLocation)
set => ComCall(16, this, 'int64', Value)
}
HimetricLocation {
get => (ComCall(17, this, 'int64*', &himetricLocation := 0), himetricLocation)
set => ComCall(18, this, 'int64', Value)
}
PixelLocationRaw {
get => (ComCall(19, this, 'int64*', &pixelLocationRaw := 0), pixelLocationRaw)
set => ComCall(20, this, 'int64', Value)
}
HimetricLocationRaw {
get => (ComCall(21, this, 'int64*', &himetricLocationRaw := 0), himetricLocationRaw)
set => ComCall(22, this, 'int64', Value)
}
Time {
get => (ComCall(23, this, 'uint*', &time := 0), time)
set => ComCall(24, this, 'uint', Value)
}
HistoryCount {
get => (ComCall(25, this, 'uint*', &historyCount := 0), historyCount)
set => ComCall(26, this, 'uint', Value)
}
InputData {
get => (ComCall(27, this, 'int*', &inputData := 0), inputData)
set => ComCall(28, this, 'int', Value)
}
KeyStates {
get => (ComCall(29, this, 'uint*', &keyStates := 0), keyStates)
set => ComCall(30, this, 'uint', Value)
}
PerformanceCount {
get => (ComCall(31, this, 'uint64*', &performanceCount := 0), performanceCount)
set => ComCall(32, this, 'uint64', Value)
}
ButtonChangeKind {
get => (ComCall(33, this, 'int*', &buttonChangeKind := 0), buttonChangeKind)
set => ComCall(34, this, 'int', Value)
}
PenFlags {
get => (ComCall(35, this, 'uint*', &penFLags := 0), penFLags)
set => ComCall(36, this, 'uint', Value)
}
PenMask {
get => (ComCall(37, this, 'uint*', &penMask := 0), penMask)
set => ComCall(38, this, 'uint', Value)
}
PenPressure {
get => (ComCall(39, this, 'uint*', &penPressure := 0), penPressure)
set => ComCall(40, this, 'uint', Value)
}
PenRotation {
get => (ComCall(41, this, 'uint*', &penRotation := 0), penRotation)
set => ComCall(42, this, 'uint', Value)
}
PenTiltX {
get => (ComCall(43, this, 'int*', &penTiltX := 0), penTiltX)
set => ComCall(44, this, 'int', Value)
}
PenTiltY {
get => (ComCall(45, this, 'int*', &penTiltY := 0), penTiltY)
set => ComCall(46, this, 'int', Value)
}
TouchFlags {
get => (ComCall(47, this, 'uint*', &touchFlags := 0), touchFlags)
set => ComCall(48, this, 'uint', Value)
}
TouchMask {
get => (ComCall(49, this, 'uint*', &touchMask := 0), touchMask)
set => ComCall(50, this, 'uint', Value)
}
TouchContact {
get => (ComCall(51, this, 'ptr', touchContact := WebView2.RECT()), touchContact)
set => (A_PtrSize = 8 ? ComCall(52, this, 'ptr', Value) : ComCall(52, this, 'int64', NumGet(Value, 'int64'), 'int64', NumGet(Value, 8, 'int64')))
}
TouchContactRaw {
get => (ComCall(53, this, 'ptr', touchContactRaw := WebView2.RECT()), touchContactRaw)
set => (A_PtrSize = 8 ? ComCall(54, this, 'ptr', Value) : ComCall(54, this, 'int64', NumGet(Value, 'int64'), 'int64', NumGet(Value, 8, 'int64')))
}
TouchOrientation {
get => (ComCall(55, this, 'uint*', &touchOrientation := 0), touchOrientation)
set => ComCall(56, this, 'uint', Value)
}
TouchPressure {
get => (ComCall(57, this, 'uint*', &touchPressure := 0), touchPressure)
set => ComCall(58, this, 'uint', Value)
}
}
class PrintSettings extends WebView2.Base {
static IID := '{377f3721-c74e-48ca-8db1-df68e51d60e2}'
Orientation {
get => (ComCall(3, this, 'int*', &orientation := 0), orientation)
set => ComCall(4, this, 'int', Value)
}
ScaleFactor {
get => (ComCall(5, this, 'double*', &scaleFactor := 0), scaleFactor)
set => ComCall(6, this, 'double', Value)
}
PageWidth {
get => (ComCall(7, this, 'double*', &pageWidth := 0), pageWidth)
set => ComCall(8, this, 'double', Value)
}
PageHeight {
get => (ComCall(9, this, 'double*', &pageHeight := 0), pageHeight)
set => ComCall(10, this, 'double', Value)
}
MarginTop {
get => (ComCall(11, this, 'double*', &marginTop := 0), marginTop)
set => ComCall(12, this, 'double', Value)
}
MarginBottom {
get => (ComCall(13, this, 'double*', &marginBottom := 0), marginBottom)
set => ComCall(14, this, 'double', Value)
}
MarginLeft {
get => (ComCall(15, this, 'double*', &marginLeft := 0), marginLeft)
set => ComCall(16, this, 'double', Value)
}
MarginRight {
get => (ComCall(17, this, 'double*', &marginRight := 0), marginRight)
set => ComCall(18, this, 'double', Value)
}
ShouldPrintBackgrounds {
get => (ComCall(19, this, 'int*', &shouldPrintBackgrounds := 0), shouldPrintBackgrounds)
set => ComCall(20, this, 'int', Value)
}
ShouldPrintSelectionOnly {
get => (ComCall(21, this, 'int*', &shouldPrintSelectionOnly := 0), shouldPrintSelectionOnly)
set => ComCall(22, this, 'int', Value)
}
ShouldPrintHeaderAndFooter {
get => (ComCall(23, this, 'int*', &shouldPrintHeaderAndFooter := 0), shouldPrintHeaderAndFooter)
set => ComCall(24, this, 'int', Value)
}
HeaderTitle {
get => (ComCall(25, this, 'ptr*', &headerTitle := 0), CoTaskMem_String(headerTitle))
set => ComCall(26, this, 'wstr', Value)
}
FooterUri {
get => (ComCall(27, this, 'ptr*', &footerUri := 0), CoTaskMem_String(footerUri))
set => ComCall(28, this, 'wstr', Value)
}
static IID_2 := '{CA7F0E1F-3484-41D1-8C1A-65CD44A63F8D}'
PageRanges {
get => (ComCall(29, this, 'ptr*', &value := 0), CoTaskMem_String(value))
set => ComCall(30, this, 'wstr', Value)
}
PagesPerSide {
get => (ComCall(31, this, 'int*', &value := 0), value)
set => ComCall(32, this, 'int', Value)
}
Copies {
get => (ComCall(33, this, 'int*', &value := 0), value)
set => ComCall(34, this, 'int', Value)
}
Collation {
get => (ComCall(35, this, 'int*', &value := 0), value)
set => ComCall(36, this, 'int', Value)
}
ColorMode {
get => (ComCall(37, this, 'int*', &value := 0), value)
set => ComCall(38, this, 'int', Value)
}
Duplex {
get => (ComCall(39, this, 'int*', &value := 0), value)
set => ComCall(40, this, 'int', Value)
}
MediaSize {
get => (ComCall(41, this, 'int*', &value := 0), value)
set => ComCall(42, this, 'int', Value)
}
PrinterName {
get => (ComCall(43, this, 'ptr*', &value := 0), CoTaskMem_String(value))
set => ComCall(44, this, 'wstr', Value)
}
}
class ProcessExtendedInfo extends WebView2.Base {
static IID := '{af4c4c2e-45db-11ee-be56-0242ac120002}'
ProcessInfo => (ComCall(3, this, 'ptr*', processInfo := WebView2.ProcessInfo()), processInfo)
AssociatedFrameInfos => (ComCall(3, this, 'ptr*', frames := WebView2.FrameInfoCollection()), frames)
}
class ProcessExtendedInfoCollection extends WebView2.List {
static IID := '{32efa696-407a-11ee-be56-0242ac120002}'
Count => (ComCall(3, this, 'uint*', &count := 0), count)
GetValueAtIndex(index) => (ComCall(4, this, 'uint', index, 'ptr*', processInfo := WebView2.ProcessExtendedInfo()), processInfo)
}
class ProcessInfo extends WebView2.Base {
static IID := '{84FA7612-3F3D-4FBF-889D-FAD000492D72}'
ProcessId => (ComCall(3, this, 'int*', &value := 0), value)
Kind => (ComCall(4, this, 'int*', &kind := 0), kind)
}
class ProcessInfoCollection extends WebView2.List {
static IID := '{402B99CD-A0CC-4FA5-B7A5-51D86A1D2339}'
Count => (ComCall(3, this, 'uint*', &count := 0), count)
GetValueAtIndex(index) => (ComCall(4, this, 'uint', index, 'ptr*', processInfo := WebView2.ProcessInfo()), processInfo)
}
class Profile extends WebView2.Base {
static IID := '{79110ad3-cd5d-4373-8bc3-c60658f17a5f}'
ProfileName => (ComCall(3, this, 'ptr*', &value := 0), CoTaskMem_String(value))
IsInPrivateModeEnabled => (ComCall(4, this, 'int*', &value := 0), value)
ProfilePath => (ComCall(5, this, 'ptr*', &value := 0), CoTaskMem_String(value))
DefaultDownloadFolderPath {
get => (ComCall(6, this, 'ptr*', &value := 0), CoTaskMem_String(value))
set => ComCall(7, this, 'wstr', Value)
}
PreferredColorScheme {
get => (ComCall(8, this, 'int*', &value := 0), value)
set => ComCall(9, this, 'int', Value)
}
static IID_2 := '{fa740d4b-5eae-4344-a8ad-74be31925397}'
ClearBrowsingDataAsync(dataKinds) => (ComCall(10, this, 'int', dataKinds, 'ptr', WebView2.AsyncHandler(&p)), p)
ClearBrowsingDataInTimeRangeAsync(dataKinds, startTime, endTime) => (ComCall(11, this, 'int', dataKinds, 'double', startTime, 'double', endTime, 'ptr', WebView2.AsyncHandler(&p)), p)
ClearBrowsingDataAllAsync() => (ComCall(12, this, 'ptr', WebView2.AsyncHandler(&p)), p)
static IID_3 := '{B188E659-5685-4E05-BDBA-FC640E0F1992}'
PreferredTrackingPreventionLevel {
get => (ComCall(13, this, 'int*', &value := 0), value)
set => ComCall(14, this, 'int', Value)
}
static IID_4 := '{8F4ae680-192e-4eC8-833a-21cfadaef628}'
SetPermissionStateAsync(permissionKind, origin, state) => (ComCall(15, this, 'int', permissionKind, 'wstr', origin, 'int', state, 'ptr', WebView2.AsyncHandler(&p)), p)
GetNonDefaultPermissionSettingsAsync() => (ComCall(16, this, 'ptr', WebView2.AsyncHandler(&p, WebView2.PermissionSettingCollectionView)), p)
static IID_5 := '{2EE5B76E-6E80-4DF2-BCD3-D4EC3340A01B}'
CookieManager => (ComCall(17, this, 'ptr*', cookieManager := WebView2.CookieManager()), cookieManager)
static IID_6 := '{BD82FA6A-1D65-4C33-B2B4-0393020CC61B}'
IsPasswordAutosaveEnabled {
get => (ComCall(18, this, 'int*', &value := 0), value)
set => ComCall(19, this, 'int', Value)
}
IsGeneralAutofillEnabled {
get => (ComCall(20, this, 'int*', &value := 0), value)
set => ComCall(21, this, 'int', Value)
}
static IID_7 := '{7b4c7906-a1aa-4cb4-b723-db09f813d541}'
AddBrowserExtensionAsync(extensionFolderPath) => (ComCall(22, this, 'wstr', extensionFolderPath, 'ptr', WebView2.AsyncHandler(&p, WebView2.BrowserExtension)), p)
GetBrowserExtensionsAsync() => (ComCall(23, this, 'ptr', WebView2.AsyncHandler(&p, WebView2.BrowserExtensionList)), p)
static IID_8 := '{fbf70c2f-eb1f-4383-85a0-163e92044011}'
Delete() => ComCall(24, this)
add_Deleted(eventHandler) => (ComCall(25, this, 'ptr', eventHandler, 'int64*', &token := 0), token)
remove_Deleted(token) => ComCall(26, this, 'int64', token)
}
class ProcessFailedEventArgs extends WebView2.Base {
static IID := '{8155a9a4-1474-4a86-8cae-151b0fa6b8ca}'
ProcessFailedKind => (ComCall(3, this, 'int*', &processFailedKind := 0), processFailedKind)
static IID_2 := '{4dab9422-46fa-4c3e-a5d2-41d2071d3680}'
Reason => (ComCall(4, this, 'int*', &reason := 0), reason)
ExitCode => (ComCall(5, this, 'int*', &exitCode := 0), exitCode)
ProcessDescription => (ComCall(6, this, 'ptr*', &processDescription := 0), CoTaskMem_String(processDescription))
FrameInfosForFailedProcess => (ComCall(7, this, 'ptr*', frames := WebView2.FrameInfoCollection()), frames)
static IID_3 := '{ab667428-094d-5fd1-b480-8b4c0fdbdf2f}'
FailureSourceModulePath => (ComCall(8, this, 'ptr*', &value := 0), CoTaskMem_String(value))
}
class RegionRectCollectionView extends WebView2.List {
static IID := '{333353B8-48BF-4449-8FCC-22697FAF5753}'
Count => (ComCall(3, this, 'uint*', &value := 0), value)
GetValueAtIndex(index) => (ComCall(4, this, 'uint', index, 'ptr', value := WebView2.RECT()), value)
}
class SaveAsUIShowingEventArgs extends WebView2.Base {
static IID := '{55902952-0e0d-5aaa-a7d0-e833cdb34f62}'
ContentMimeType => (ComCall(3, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Cancel {
set => ComCall(4, this, 'int', Value)
get => (ComCall(5, this, 'int*', &value := 0), value)
}
SuppressDefaultDialog {
set => ComCall(6, this, 'int', Value)
get => (ComCall(7, this, 'int*', &value := 0), value)
}
GetDeferral() => (ComCall(8, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
SaveAsFilePath {
set => ComCall(9, this, 'wstr', Value)
get => (ComCall(10, this, 'ptr*', &value := 0), CoTaskMem_String(value))
}
AllowReplace {
set => ComCall(11, this, 'int', Value)
get => (ComCall(12, this, 'int*', &value := 0), value)
}
Kind {
set => ComCall(13, this, 'int', Value)
get => (ComCall(14, this, 'int*', &value := 0), value)
}
}
class SaveFileSecurityCheckStartingEventArgs extends WebView2.Base {
static IID := '{cf4ff1d1-5a67-5660-8d63-ef699881ea65}'
CancelSave {
get => (ComCall(3, this, 'int*', &value := 0), value)
set => ComCall(4, this, 'int', Value)
}
DocumentOriginUri => (ComCall(5, this, 'ptr*', &value := 0), CoTaskMem_String(value))
FileExtension => (ComCall(6, this, 'ptr*', &value := 0), CoTaskMem_String(value))
FilePath => (ComCall(7, this, 'ptr*', &value := 0), CoTaskMem_String(value))
SuppressDefaultPolicy {
get => (ComCall(8, this, 'int*', &value := 0), value)
set => ComCall(9, this, 'int', Value)
}
GetDeferral() => (ComCall(10, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
}
class ScreenCaptureStartingEventArgs extends WebView2.Base {
static IID := '{892c03fd-aee3-5eba-a1fa-6fd2f6484b2b}'
Cancel {
get => (ComCall(3, this, 'int*', &value := 0), value)
set => ComCall(4, this, 'int', Value)
}
Handled {
get => (ComCall(5, this, 'int*', &value := 0), value)
set => ComCall(6, this, 'int', Value)
}
OriginalSourceFrameInfo => (ComCall(7, this, 'ptr*', value := WebView2.FrameInfo()), value)
GetDeferral() => (ComCall(8, this, 'ptr*', value := WebView2.Deferral()), value)
}
class ScriptDialogOpeningEventArgs extends WebView2.Base {
static IID := '{7390bb70-abe0-4843-9529-f143b31b03d6}'
Uri => (ComCall(3, this, 'ptr*', &uri := 0), CoTaskMem_String(uri))
Kind => (ComCall(4, this, 'int*', &kind := 0), kind)
Message => (ComCall(5, this, 'ptr*', &message := 0), CoTaskMem_String(message))
Accept() => ComCall(6, this)
DefaultText => (ComCall(7, this, 'ptr*', &defaultText := 0), CoTaskMem_String(defaultText))
ResultText {
get => (ComCall(8, this, 'ptr*', &resultText := 0), CoTaskMem_String(resultText))
set => ComCall(9, this, 'wstr', Value)
}
GetDeferral() => (ComCall(10, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
}
class ScriptException extends WebView2.Base {
static IID := '{054DAE00-84A3-49FF-BC17-4012A90BC9FD}'
LineNumber => (ComCall(3, this, 'uint*', &value := 0), value)
ColumnNumber => (ComCall(4, this, 'uint*', &value := 0), value)
Name => (ComCall(5, this, 'ptr*', &value := 0), CoTaskMem_String(value))
Message => (ComCall(6, this, 'ptr*', &value := 0), CoTaskMem_String(value))
ToJson => (ComCall(7, this, 'ptr*', &value := 0), CoTaskMem_String(value))
}
class ServerCertificateErrorDetectedEventArgs extends WebView2.Base {
static IID := '{012193ED-7C13-48FF-969D-A84C1F432A14}'
ErrorStatus => (ComCall(3, this, 'int*', &value := 0), value)
RequestUri => (ComCall(4, this, 'ptr*', &value := 0), CoTaskMem_String(value))
ServerCertificate => (ComCall(5, this, 'ptr*', value := WebView2.Certificate()), value)
Action {
get => (ComCall(6, this, 'int*', &value := 0), value)
set => ComCall(7, this, 'int', Value)
}
GetDeferral() => (ComCall(8, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
}
class Settings extends WebView2.Base {
static IID := '{e562e4f0-d7fa-43ac-8d71-c05150499f00}'
IsScriptEnabled {
get => (ComCall(3, this, 'int*', &isScriptEnabled := 0), isScriptEnabled)
set => ComCall(4, this, 'int', Value)
}
IsWebMessageEnabled {
get => (ComCall(5, this, 'int*', &isWebMessageEnabled := 0), isWebMessageEnabled)
set => ComCall(6, this, 'int', Value)
}
AreDefaultScriptDialogsEnabled {
get => (ComCall(7, this, 'int*', &areDefaultScriptDialogsEnabled := 0), areDefaultScriptDialogsEnabled)
set => ComCall(8, this, 'int', Value)
}
IsStatusBarEnabled {
get => (ComCall(9, this, 'int*', &isStatusBarEnabled := 0), isStatusBarEnabled)
set => ComCall(10, this, 'int', Value)
}
AreDevToolsEnabled {
get => (ComCall(11, this, 'int*', &areDevToolsEnabled := 0), areDevToolsEnabled)
set => ComCall(12, this, 'int', Value)
}
AreDefaultContextMenusEnabled {
get => (ComCall(13, this, 'int*', &enabled := 0), enabled)
set => ComCall(14, this, 'int', Value)
}
AreHostObjectsAllowed {
get => (ComCall(15, this, 'int*', &allowed := 0), allowed)
set => ComCall(16, this, 'int', Value)
}
IsZoomControlEnabled {
get => (ComCall(17, this, 'int*', &enabled := 0), enabled)
set => ComCall(18, this, 'int', Value)
}
IsBuiltInErrorPageEnabled {
get => (ComCall(19, this, 'int*', &enabled := 0), enabled)
set => ComCall(20, this, 'int', Value)
}
static IID_2 := '{ee9a0f68-f46c-4e32-ac23-ef8cac224d2a}'
UserAgent {
get => (ComCall(21, this, 'ptr*', &userAgent := 0), CoTaskMem_String(userAgent))
set => ComCall(22, this, 'wstr', Value)
}
static IID_3 := '{fdb5ab74-af33-4854-84f0-0a631deb5eba}'
AreBrowserAcceleratorKeysEnabled {
get => (ComCall(23, this, 'int*', &areBrowserAcceleratorKeysEnabled := 0), areBrowserAcceleratorKeysEnabled)
set => ComCall(24, this, 'int', Value)
}
static IID_4 := '{cb56846c-4168-4d53-b04f-03b6d6796ff2}'
IsPasswordAutosaveEnabled {
get => (ComCall(25, this, 'int*', &value := 0), value)
set => ComCall(26, this, 'int', Value)
}
IsGeneralAutofillEnabled {
get => (ComCall(27, this, 'int*', &value := 0), value)
set => ComCall(28, this, 'int', Value)
}
static IID_5 := '{183e7052-1d03-43a0-ab99-98e043b66b39}'
IsPinchZoomEnabled {
get => (ComCall(29, this, 'int*', &enabled := 0), enabled)
set => ComCall(30, this, 'int', Value)
}
static IID_6 := '{11cb3acd-9bc8-43b8-83bf-f40753714f87}'
IsSwipeNavigationEnabled {
get => (ComCall(31, this, 'int*', &enabled := 0), enabled)
set => ComCall(32, this, 'int', Value)
}
static IID_7 := '{488dc902-35ef-42d2-bc7d-94b65c4bc49c}'
HiddenPdfToolbarItems {
get => (ComCall(33, this, 'int*', &hidden_pdf_toolbar_items := 0), hidden_pdf_toolbar_items)
set => ComCall(34, this, 'int', Value)
}
static IID_8 := '{9e6b0e8f-86ad-4e81-8147-a9b5edb68650}'
IsReputationCheckingRequired {
get => (ComCall(35, this, 'int*', &value := 0), value)
set => ComCall(36, this, 'int', Value)
}
static IID_9 := '{0528A73B-E92D-49F4-927A-E547DDDAA37D}'
IsNonClientRegionSupportEnabled {
get => (ComCall(37, this, 'int*', &enabled := 0), enabled)
set => ComCall(38, this, 'int', Value)
}
}
class SharedBuffer extends WebView2.Base {
static IID := '{B747A495-0C6F-449E-97B8-2F81E9D6AB43}'
Size => (ComCall(3, this, 'uint64', &value := 0), value)
Buffer => (ComCall(4, this, 'ptr*', &value := 0), value)
OpenStream() => (ComCall(5, this, 'ptr*', value := WebView2.Stream()), value)
FileMappingHandle => (ComCall(6, this, 'ptr*', &value := 0), value)
Close() => ComCall(7, this)
}
class SourceChangedEventArgs extends WebView2.Base {
static IID := '{31e0e545-1dba-4266-8914-f63848a1f7d7}'
IsNewDocument => (ComCall(3, this, 'int*', &isNewDocument := 0), isNewDocument)
}
class Stream extends WebView2.Base {
ToBuffer() {
DllCall('shlwapi\IStream_Reset', 'ptr', this)
DllCall('shlwapi\IStream_Size', 'ptr', this, 'uint64*', &sz := 0)
DllCall('shlwapi\IStream_Read', 'ptr', this, 'ptr', buf := Buffer(sz), 'uint', sz)
return buf
}
ToString(encoding := 'utf-8') => StrGet(this.ToBuffer(), encoding)
}
class StringCollection extends WebView2.List {
static IID := '{f41f3f8a-bcc3-11eb-8529-0242ac130003}'
Count => (ComCall(3, this, 'uint*', &value := 0), value)
GetValueAtIndex(index) => (ComCall(4, this, 'uint', index, 'ptr*', &value := 0), CoTaskMem_String(value))
}
class WebMessageReceivedEventArgs extends WebView2.Base {
static IID := '{0f99a40c-e962-4207-9e92-e3d542eff849}'
Source => (ComCall(3, this, 'ptr*', &source := 0), CoTaskMem_String(source))
WebMessageAsJson => (ComCall(4, this, 'ptr*', &webMessageAsJson := 0), CoTaskMem_String(webMessageAsJson))
TryGetWebMessageAsString() => (ComCall(5, this, 'ptr*', &webMessageAsString := 0), CoTaskMem_String(webMessageAsString))
static IID_2 := '{06fc7ab7-c90c-4297-9389-33ca01cf6d5e}'
AdditionalObjects => (ComCall(6, this, 'ptr*', value := WebView2.ObjectCollectionView()), value)
}
class WebResourceRequest extends WebView2.Base {
static IID := '{97055cd4-512c-4264-8b5f-e3f446cea6a5}'
Uri {
get => (ComCall(3, this, 'ptr*', &uri := 0), CoTaskMem_String(uri))
set => ComCall(4, this, 'wstr', Value)
}
Method {
get => (ComCall(5, this, 'ptr*', &method := 0), CoTaskMem_String(method))
set => ComCall(6, this, 'wstr', Value)
}
Content {
get => (ComCall(7, this, 'ptr*', content := WebView2.Stream()), content)
set => ComCall(8, this, 'ptr', Value)
}
Headers => (ComCall(9, this, 'ptr*', headers := WebView2.HttpRequestHeaders()), headers)
}
class WebResourceRequestedEventArgs extends WebView2.Base {
static IID := '{453e667f-12c7-49d4-be6d-ddbe7956f57a}'
Request => (ComCall(3, this, 'ptr*', request := WebView2.WebResourceRequest()), request)
Response {
get => (ComCall(4, this, 'ptr*', response := WebView2.WebResourceResponse()), response)
set => ComCall(5, this, 'ptr', Value)
}
GetDeferral() => (ComCall(6, this, 'ptr*', deferral := WebView2.Deferral()), deferral)
ResourceContext => (ComCall(7, this, 'int*', &context := 0), context)
static IID_2 := '{9C562C24-B219-4D7F-92F6-B187FBBADD56}'
RequestedSourceKind => (ComCall(8, this, 'int*', &requestedSourceKind := 0), requestedSourceKind)
}
class WebResourceResponse extends WebView2.Base {
static IID := '{aafcc94f-fa27-48fd-97df-830ef75aaec9}'
Content {
get => (ComCall(3, this, 'ptr*', content := WebView2.Stream()), content)
set => ComCall(4, this, 'ptr', Value)
}
Headers => (ComCall(5, this, 'ptr*', headers := WebView2.HttpResponseHeaders()), headers)
StatusCode {
get => (ComCall(6, this, 'int*', &statusCode := 0), statusCode)
set => ComCall(7, this, 'int', Value)
}
ReasonPhrase {
get => (ComCall(8, this, 'ptr*', &reasonPhrase := 0), CoTaskMem_String(reasonPhrase))
set => ComCall(9, this, 'wstr', Value)
}
}
class WebResourceResponseReceivedEventArgs extends WebView2.Base {
static IID := '{D1DB483D-6796-4B8B-80FC-13712BB716F4}'
Request => (ComCall(3, this, 'ptr*', request := WebView2.WebResourceRequest()), request)
Response => (ComCall(4, this, 'ptr*', response := WebView2.WebResourceResponseView()), response)
}
class WebResourceResponseView extends WebView2.Base {
static IID := '{79701053-7759-4162-8F7D-F1B3F084928D}'
Headers => (ComCall(3, this, 'ptr*', headers := WebView2.HttpResponseHeaders()), headers)
StatusCode => (ComCall(4, this, 'int*', &statusCode := 0), statusCode)
ReasonPhrase => (ComCall(5, this, 'ptr*', &reasonPhrase := 0), CoTaskMem_String(reasonPhrase))
GetContentAsync() => (ComCall(6, this, 'ptr', WebView2.AsyncHandler(&p, WebView2.Stream)), p)
}
class WindowFeatures extends WebView2.Base {
static IID := '{5eaf559f-b46e-4397-8860-e422f287ff1e}'
HasPosition => (ComCall(3, this, 'int*', &value := 0), value)
HasSize => (ComCall(4, this, 'int*', &value := 0), value)
Left => (ComCall(5, this, 'uint*', &value := 0), value)
Top => (ComCall(6, this, 'uint*', &value := 0), value)
Height => (ComCall(7, this, 'uint*', &value := 0), value)
Width => (ComCall(8, this, 'uint*', &value := 0), value)
ShouldDisplayMenuBar => (ComCall(9, this, 'int*', &value := 0), value)
ShouldDisplayStatus => (ComCall(10, this, 'int*', &value := 0), value)
ShouldDisplayToolbar => (ComCall(11, this, 'int*', &value := 0), value)
ShouldDisplayScrollBars => (ComCall(12, this, 'int*', &value := 0), value)
}
class PHYSICAL_KEY_STATUS extends Buffer {
__New() => super.__New(24)
RepeatCount {
get => NumGet(this, 'uint')
set => NumPut('uint', Value, this)
}
ScanCode {
get => NumGet(this, 4, 'uint')
set => NumPut('uint', Value, this, 4)
}
IsExtendedKey {
get => NumGet(this, 8, 'int')
set => NumPut('int', Value, this, 8)
}
IsMenuKeyDown {
get => NumGet(this, 12, 'int')
set => NumPut('int', Value, this, 12)
}
WasKeyDown {
get => NumGet(this, 16, 'int')
set => NumPut('int', Value, this, 16)
}
IsKeyReleased {
get => NumGet(this, 20, 'int')
set => NumPut('int', Value, this, 20)
}
}
class RECT extends Buffer {
__New() => super.__New(16)
left {
get => NumGet(this, 'int')
set => NumPut('int', Value, this)
}
top {
get => NumGet(this, 4, 'int')
set => NumPut('int', Value, this, 4)
}
right {
get => NumGet(this, 8, 'int')
set => NumPut('int', Value, this, 8)
}
bottom {
get => NumGet(this, 12, 'int')
set => NumPut('int', Value, this, 12)
}
}
static BOUNDS_MODE := { USE_RAW_PIXELS: 0, USE_RASTERIZATION_SCALE: 1 }
static BROWSER_PROCESS_EXIT_KIND := { NORMAL: 0, FAILED: 1 }
static BROWSING_DATA_KINDS := { FILE_SYSTEMS: (1 << 0), INDEXED_DB: (1 << 1), LOCAL_STORAGE: (1 << 2), WEB_SQL: (1 << 3), CACHE_STORAGE: (1 << 4), ALL_DOM_STORAGE: (1 << 5), COOKIES: (1 << 6), ALL_SITE: (1 << 7), DISK_CACHE: (1 << 8), DOWNLOAD_HISTORY: (1 << 9), GENERAL_AUTOFILL: (1 << 10), PASSWORD_AUTOSAVE: (1 << 11), BROWSING_HISTORY: (1 << 12), SETTINGS: (1 << 13), ALL_PROFILE: (1 << 14), SERVICE_WORKERS: (1 << 15) }
static CAPTURE_PREVIEW_IMAGE_FORMAT := { PNG: 0, JPEG: 1 }
static CHANNEL_SEARCH_KIND := { MOST_STABLE: 0, LEAST_STABLE: 1 }
static CLIENT_CERTIFICATE_KIND := { SMART_CARD: 0, PIN: 1, OTHER: 2 }
static CONTEXT_MENU_ITEM_KIND := { COMMAND: 0, CHECK_BOX: 1, RADIO: 2, SEPARATOR: 3, SUBMENU: 4 }
static CONTEXT_MENU_TARGET_KIND := { PAGE: 0, IMAGE: 1, SELECTED_TEXT: 2, AUDIO: 3, VIDEO: 4 }
static COOKIE_SAME_SITE_KIND := { NONE: 0, LAX: 1, STRICT: 2 }
static DEFAULT_DOWNLOAD_DIALOG_CORNER_ALIGNMENT := { TOP_LEFT: 0, TOP_RIGHT: 1, BOTTOM_LEFT: 2, BOTTOM_RIGHT: 3 }
static DOWNLOAD_INTERRUPT_REASON := { NONE: 0, FILE_FAILED: 1, FILE_ACCESS_DENIED: 2, FILE_NO_SPACE: 3, FILE_NAME_TOO_LONG: 4, FILE_TOO_LARGE: 5, FILE_MALICIOUS: 6, FILE_TRANSIENT_ERROR: 7, FILE_BLOCKED_BY_POLICY: 8, FILE_SECURITY_CHECK_FAILED: 9, FILE_TOO_SHORT: 10, FILE_HASH_MISMATCH: 11, NETWORK_FAILED: 12, NETWORK_TIMEOUT: 13, NETWORK_DISCONNECTED: 14, NETWORK_SERVER_DOWN: 15, NETWORK_INVALID_REQUEST: 16, SERVER_FAILED: 17, SERVER_NO_RANGE: 18, SERVER_BAD_CONTENT: 19, SERVER_UNAUTHORIZED: 20, SERVER_CERTIFICATE_PROBLEM: 21, SERVER_FORBIDDEN: 22, SERVER_UNEXPECTED_RESPONSE: 23, SERVER_CONTENT_LENGTH_MISMATCH: 24, SERVER_CROSS_ORIGIN_REDIRECT: 25, USER_CANCELED: 26, USER_SHUTDOWN: 27, USER_PAUSED: 28, DOWNLOAD_PROCESS_CRASHED: 29 }
static DOWNLOAD_STATE := { IN_PROGRESS: 0, INTERRUPTED: 1, COMPLETED: 2 }
static FAVICON_IMAGE_FORMAT := { PNG: 0, JPEG: 1 }
static FILE_SYSTEM_HANDLE_KIND := { FILE: 0, DIRECTORY: 1 }
static FILE_SYSTEM_HANDLE_PERMISSION := { READ_ONLY: 0, READ_WRITE: 1 }
static FRAME_KIND := { UNKNOWN: 0, MAIN_FRAME: 1, IFRAME: 2, EMBED: 3, OBJECT: 4 }
static HOST_RESOURCE_ACCESS_KIND := { DENY: 0, ALLOW: 1, DENY_CORS: 2 }
static KEY_EVENT_KIND := { KEY_DOWN: 0, KEY_UP: 1, SYSTEM_KEY_DOWN: 2, SYSTEM_KEY_UP: 3 }
static MEMORY_USAGE_TARGET_LEVEL := { NORMAL: 0, LOW: 1 }
static MOUSE_EVENT_KIND := { HORIZONTAL_WHEEL: 0x20e, LEFT_BUTTON_DOUBLE_CLICK: 0x203, LEFT_BUTTON_DOWN: 0x201, LEFT_BUTTON_UP: 0x202, LEAVE: 0x2a3, MIDDLE_BUTTON_DOUBLE_CLICK: 0x209, MIDDLE_BUTTON_DOWN: 0x207, MIDDLE_BUTTON_UP: 0x208, MOVE: 0x200, RIGHT_BUTTON_DOUBLE_CLICK: 0x206, RIGHT_BUTTON_DOWN: 0x204, RIGHT_BUTTON_UP: 0x205, WHEEL: 0x20a, X_BUTTON_DOUBLE_CLICK: 0x20d, X_BUTTON_DOWN: 0x20b, X_BUTTON_UP: 0x20c, NON_CLIENT_RIGHT_BUTTON_DOWN: 0xa4, NON_CLIENT_RIGHT_BUTTON_UP: 0xa5 }
static MOUSE_EVENT_VIRTUAL_KEYS := { NONE: 0, LEFT_BUTTON: 0x1, RIGHT_BUTTON: 0x2, SHIFT: 0x4, CONTROL: 0x8, MIDDLE_BUTTON: 0x10, X_BUTTON1: 0x20, X_BUTTON2: 0x40 }
static MOVE_FOCUS_REASON := { PROGRAMMATIC: 0, NEXT: 1, PREVIOUS: 2 }
static NAVIGATION_KIND := { RELOAD: 0, BACK_OR_FORWARD: 1, NEW_DOCUMENT: 2 }
static NON_CLIENT_REGION_KIND := { NOWHERE: 0, CLIENT: 1, CAPTION: 2, MINIMIZE: 8, MAXIMIZE: 9, LOSE: 20 }
static PDF_TOOLBAR_ITEMS := { ITEMS_NONE: 0, ITEMS_SAVE: 0x1, ITEMS_PRINT: 0x2, ITEMS_SAVE_AS: 0x4, ITEMS_ZOOM_IN: 0x8, ITEMS_ZOOM_OUT: 0x10, ITEMS_ROTATE: 0x20, ITEMS_FIT_PAGE: 0x40, ITEMS_PAGE_LAYOUT: 0x80, ITEMS_BOOKMARKS: 0x100, ITEMS_PAGE_SELECTOR: 0x200, ITEMS_SEARCH: 0x400, ITEMS_FULL_SCREEN: 0x800, ITEMS_MORE_SETTINGS: 0x1000 }
static PERMISSION_KIND := { UNKNOWN_PERMISSION: 0, MICROPHONE: 1, CAMERA: 2, GEOLOCATION: 3, NOTIFICATIONS: 4, OTHER_SENSORS: 5, CLIPBOARD_READ: 6, MULTIPLE_AUTOMATIC_DOWNLOADS: 7, FILE_READ_WRITE: 8, AUTOPLAY: 9, LOCAL_FONTS: 10, MIDI_SYSTEM_EXCLUSIVE_MESSAGES: 11, WINDOW_MANAGEMENT: 12 }
static PERMISSION_STATE := { DEFAULT: 0, ALLOW: 1, DENY: 2 }
static POINTER_EVENT_KIND := { ACTIVATE: 0x24b, DOWN: 0x246, ENTER: 0x249, LEAVE: 0x24a, UP: 0x247, UPDATE: 0x245 }
static PREFERRED_COLOR_SCHEME := { AUTO: 0, LIGHT: 1, DARK: 2 }
static PRINT_COLLATION := { DEFAULT: 0, COLLATED: 1, UNCOLLATED: 2 }
static PRINT_COLOR_MODE := { DEFAULT: 0, COLOR: 1, GRAYSCALE: 2 }
static PRINT_DIALOG_KIND := { BROWSER: 0, SYSTEM: 1 }
static PRINT_DUPLEX := { DEFAULT: 0, ONE_SIDED: 1, TWO_SIDED_LONG_EDGE: 2, TWO_SIDED_SHORT_EDGE: 3 }
static PRINT_MEDIA_SIZE := { DEFAULT: 0, CUSTOM: 1 }
static PRINT_ORIENTATION := { PORTRAIT: 0, LANDSCAPE: 1 }
static PRINT_STATUS := { SUCCEEDED: 0, PRINTER_UNAVAILABLE: 1, OTHER_ERROR: 2 }
static PROCESS_FAILED_KIND := { BROWSER_PROCESS_EXITED: 0, RENDER_PROCESS_EXITED: 1, RENDER_PROCESS_UNRESPONSIVE: 2, FRAME_RENDER_PROCESS_EXITED: 3, UTILITY_PROCESS_EXITED: 4, SANDBOX_HELPER_PROCESS_EXITED: 5, GPU_PROCESS_EXITED: 6, PPAPI_PLUGIN_PROCESS_EXITED: 7, PPAPI_BROKER_PROCESS_EXITED: 8, UNKNOWN_PROCESS_EXITED: 9 }
static PROCESS_FAILED_REASON := { UNEXPECTED: 0, UNRESPONSIVE: 1, TERMINATED: 2, CRASHED: 3, LAUNCH_FAILED: 4, OUT_OF_MEMORY: 5, PROFILE_DELETED: 6 }
static PROCESS_KIND := { BROWSER: 0, RENDERER: 1, UTILITY: 2, SANDBOX_HELPER: 3, GPU: 4, PPAPI_PLUGIN: 5, PPAPI_BROKER: 6 }
static RELEASE_CHANNELS := { NONE: 0, STABLE: 1, BETA: 2, DEV: 4, CANARY: 8 }
static SAVE_AS_KIND := { DEFAULT: 0, HTML_ONLY: 1, SINGLE_FILE: 2, COMPLETE: 3 }
static SAVE_AS_UI_RESULT := { SUCCESS: 0, INVALID_PATH: 1, FILE_ALREADY_EXISTS: 2, KIND_NOT_SUPPORTED: 3, CANCELLED: 4 }
static SCRIPT_DIALOG_KIND := { ALERT: 0, CONFIRM: 1, PROMPT: 2, BEFOREUNLOAD: 3 }
static SCROLLBAR_STYLE := { DEFAULT: 0, FLUENT_OVERLAY: 1 }
static SERVER_CERTIFICATE_ERROR_ACTION := { ALWAYS_ALLOW: 0, CANCEL: 1, DEFAULT: 2 }
static SHARED_BUFFER_ACCESS := { READ_ONLY: 0, READ_WRITE: 1 }
static TEXT_DIRECTION_KIND := { DEFAULT: 0, LEFT_TO_RIGHT: 1, RIGHT_TO_LEFT: 2 }
static TRACKING_PREVENTION_LEVEL := { NONE: 0, BASIC: 1, BALANCED: 2, STRICT: 3 }
static WEB_ERROR_STATUS := { UNKNOWN: 0, CERTIFICATE_COMMON_NAME_IS_INCORRECT: 1, CERTIFICATE_EXPIRED: 2, CLIENT_CERTIFICATE_CONTAINS_ERRORS: 3, CERTIFICATE_REVOKED: 4, CERTIFICATE_IS_INVALID: 5, SERVER_UNREACHABLE: 6, TIMEOUT: 7, ERROR_HTTP_INVALID_SERVER_RESPONSE: 8, CONNECTION_ABORTED: 9, CONNECTION_RESET: 10, DISCONNECTED: 11, CANNOT_CONNECT: 12, HOST_NAME_NOT_RESOLVED: 13, OPERATION_CANCELED: 14, REDIRECT_FAILED: 15, UNEXPECTED_ERROR: 16, VALID_AUTHENTICATION_CREDENTIALS_REQUIRED: 17, VALID_PROXY_AUTHENTICATION_REQUIRED: 18 }
static WEB_RESOURCE_CONTEXT := { ALL: 0, DOCUMENT: 1, STYLESHEET: 2, IMAGE: 3, MEDIA: 4, FONT: 5, SCRIPT: 6, XML_HTTP_REQUEST: 7, FETCH: 8, TEXT_TRACK: 9, EVENT_SOURCE: 10, WEBSOCKET: 11, MANIFEST: 12, SIGNED_EXCHANGE: 13, PING: 14, CSP_VIOLATION_REPORT: 15, OTHER: 16 }
static WEB_RESOURCE_REQUEST_SOURCE_KINDS := { NONE: 0, DOCUMENT: 1, SHARED_WORKER: 2, SERVICE_WORKER: 4, ALL: 0Xffffffff }
}
CoTaskMem_String(ptr) {
s := StrGet(ptr), DllCall('ole32\CoTaskMemFree', 'ptr', ptr)
return s
}
class ComVar extends Buffer {
static Call(vVal := 0, vType := 0xC, convert := false) {
static size := 8 + 2 * A_PtrSize
if vVal is ComVar
return vVal
var := super(size, 0), IsObject(vVal) && vType := 0xC
var.ref := ref := ComValue(0x4000 | vType, var.Ptr + (vType = 0xC ? 0 : 8))
if convert && (vVal is Array) {
switch Type(vVal[1]) {
case "Integer": vType := 3
case "String": vType := 8
case "Float": vType := 5
case "ComValue", "ComObject": vType := ComObjType(vVal[1])
default: vType := 0xC
}
ComObjFlags(ref[] := obj := ComObjArray(vType, vVal.Length), i := -1)
for v in vVal
obj[++i] := v
} else ref[] := vVal
if vType & 0xC
var.IsVariant := 1
return var
}
__Delete() => DllCall("oleaut32\VariantClear", "ptr", this)
__Item {
get => this.ref[]
set => this.ref[] := Value
}
Type {
get => NumGet(this, "ushort")
set {
if (!this.IsVariant)
throw PropertyError("VarType is not VT_VARIANT, Type is read-only.", -2)
NumPut("ushort", Value, this)
}
}
static Prototype.IsVariant := 0
static Prototype.ref := 0
}
class Promise {
static Prototype.status := 'pending'
static Prototype.result := ''
static Prototype.thrown := false
__New(executor) {
this.callbacks := []
try
(executor.MaxParams = 1) ? executor(resolve) : executor(resolve, reject)
catch Any as e
reject(e)
resolve(value := '') {
if value is Promise {
if !ObjHasOwnProp(value, 'status') {
if this !== value
return value.onCompleted(resolve)
this.status := 'rejected', this.result := ValueError('Chaining cycle detected for promise', -1)
} else if this
this.status := value.status, this.result := value.result
else return
} else if this
this.status := 'fulfilled', this.result := value
else return
SetTimer(task.Bind(this), -1), this := 0
}
reject(reason?) {
if !this
return
this.status := 'rejected', this.result := reason ?? Error(, -1)
SetTimer(task.Bind(this), -1), this := 0
}
static task(this) {
for cb in this.DeleteProp('callbacks')
cb(this)
else if !ObjHasOwnProp(this, 'thrown') && this.status == 'rejected' && this.thrown := true
throw this.result
}
}
onCompleted(callback) {
ObjHasOwnProp(this, 'callbacks') ? this.callbacks.Push(callback) : nextTick(this, callback)
static nextTick(this, callback) => SetTimer(() => callback(this), -1)
}
onSettled(onfulfilled, onrejected := Promise.throw) {
this.onCompleted(val => (val.status == 'fulfilled' ? onfulfilled : onrejected)(val.result))
}
then(onfulfilled, onrejected := Promise.throw) {
return Promise(executor)
executor(resolve, reject) {
this.onCompleted(task)
task(p1) {
try
resolve((p1.status == 'fulfilled' ? onfulfilled : onrejected)(p1.result))
catch Any as e
reject(e)
}
}
}
catch(onrejected) => this.then(val => val, onrejected)
finally(onfinally) => this.then(
val => (onfinally(), val),
err => (onfinally(), (Promise.throw)(err))
)
await2(timeout := -1) {
end := A_TickCount + timeout, old := Critical(0)
while (pending := !ObjHasOwnProp(this, 'status')) && (timeout < 0 || A_TickCount < end)
Sleep(1)
Critical(old)
if !pending && this.status == 'fulfilled'
return this.result
throw pending ? TimeoutError() : (this.thrown := true) && this.result
}
await(timeout := -1) {
static hEvent := DllCall('CreateEvent', 'ptr', 0, 'int', 1, 'int', 0, 'ptr', 0, 'ptr')
static __del := { Ptr: hEvent, __Delete: this => DllCall('CloseHandle', 'ptr', this) }
static msg := Buffer(4 * A_PtrSize + 16)
t := A_TickCount, r := 258, old := Critical(0)
while (pending := !ObjHasOwnProp(this, 'status')) && timeout &&
(DllCall('PeekMessage', 'ptr', msg, 'ptr', 0, 'uint', 0, 'uint', 0, 'uint', 0) ||
1 == r := DllCall('MsgWaitForMultipleObjects', 'uint', 1, 'ptr*', hEvent,
'int', 0, 'uint', timeout, 'uint', 7423, 'uint'))
Sleep(-1), (timeout < 0) || timeout := Max(timeout - A_TickCount + t, 0)
Critical(old)
if !pending && this.status == 'fulfilled'
return this.result
throw pending ? r == 0xffffffff ? OSError() : TimeoutError() : (this.thrown := true) && this.result
}
static throw() {
throw this
}
static resolve(value) => { base: this.Prototype, result: value, status: 'fulfilled' }
static reject(reason) => Promise((_, reject) => reject(reason))
static all(promises) {
return Promise(executor)
executor(resolve, reject) {
res := [], count := res.Length := promises.Length
resolve2 := (index, val) => (res[index] := val, !--count && resolve(res))
for val in promises {
if val is Promise
val.onSettled(resolve2.Bind(A_Index), reject)
else resolve2(A_Index, val)
} else resolve(res)
}
}
static allSettled(promises) {
return Promise(executor)
executor(resolve, reject) {
res := [], count := res.Length := promises.Length
callback := (index, val) => (res[index] := { result: val.result, status: val.status }, !--count && resolve(res))
for val in promises {
if val is Promise
val.onCompleted(callback.Bind(A_Index))
else res[A_Index] := { result: val, status: 'fulfilled' }, !--count && resolve(res)
} else resolve(res)
}
}
static any(promises) {
return Promise(executor)
executor(resolve, reject) {
errs := [], count := errs.Length := promises.Length
reject2 := (index, err) => (errs[index] := err, !--count && (
err := Error('All promises were rejected'), err.errors := errs, reject(err)))
for val in promises
val.onSettled(resolve, reject2.Bind(A_Index))
}
}
static race(promises) {
return Promise(executor)
executor(resolve, reject) {
for val in promises
if val is Promise
val.onSettled(resolve, reject)
else return resolve(val)
}
}
static try(fn) {
try {
val := fn()
return Promise.resolve(val)
} catch Any as e
return Promise.reject(e)
}
static withResolvers() {
local resolvers := 0
resolvers.promise := Promise((resolve, reject) => resolvers := { resolve: resolve, reject: reject })
return resolvers
}
}
Persistent
SendMode("Input")
SetKeyDelay(-1, -1)
global G_AppName := "Rukia Binder"
global G_Gui := 0
global G_Ctrl := 0
global G_Core := 0
global G_Env := 0
global G_OverlayGui := 0
global G_OverlayCtrl := 0
global G_OverlayCore := 0
global G_Root := ""
global G_UiDir := ""
global G_TriggerFile := ""
global G_MaleTriggerFile := ""
global G_FemaleTriggerFile := ""
global G_CustomTriggerFile := ""
global G_DeletedTriggerFile := ""
global G_StatsFile := ""
global G_UsageFile := ""
global G_SettingsFile := ""
global G_PunishmentFile := ""
global G_Enabled := true
global G_PasteTriggers := false
global G_Gender := "male"
global G_DailyGoal := 250
global G_DailyGoals := Map()
global G_Discord := ""
global G_GaDiscord := ""
global G_ZgaDiscord := ""
global G_Triggers := []
global G_CustomTriggers := Map()
global G_DeletedTriggers := Map()
global G_Hotstrings := []
global G_OverlayHotkey := "F7"
global G_OverlayHotkeyAhk := "F7"
global G_OverlayHotkeyRegistered := ""
global G_OverlaySize := "normal"
global G_OverlayOpacity := 96
global G_OverlayX := -1
global G_OverlayY := -1
global G_PunishmentCommands := ""
global G_PunishmentCooldown := 3
global G_PunishmentRunning := false
global G_PunishmentCancel := false
global G_PunishmentProgress := 0
global G_Daily := Map()
global G_Usage := Map()
global G_History := []
global G_StartedAt := A_TickCount
global G_LastPush := 0
global G_TuneHotkey := "F9"
global G_TuneHotkeyRegistered := ""
global G_TunePointHotkey := "Ctrl+F9"
global G_TunePointHotkeyRegistered := ""
global G_TunePanelHotkey := "Ctrl+Shift+F9"
global G_TunePanelHotkeyRegistered := ""
global G_TuneHold := 20
global G_TuneInterval := 15
global G_TuneX := -1
global G_TuneY := -1
global G_TuneSound := false
global G_TuneRunning := false
global G_TuneTarget := 0
global G_TuneLoopActive := false
global G_TunePanelShown := false
global G_AppVersion := "3.31"
global G_BuildTag := G_AppVersion
global G_UpdateRepo := "maksimkasketch/rukia-binder"
global G_UpdateAuto := true
global G_UpdateState := "idle"
global G_UpdateMessage := ""
global G_UpdateLatest := ""
global G_UpdateNotes := ""
global G_UpdateUrl := ""
global G_UpdateSha := ""
global G_UpdateSize := 0
global G_UpdatePoll := {last: 0, notBefore: 0, failures: 0, etag: "", cached: 0}
global G_ScrapeGui := 0
global G_ScrapeCtrl := 0
global G_ScrapeCore := 0
global G_ScrapeQueue := []
global G_ScrapeMode := ""
global G_ScrapeBuffer := ""
global G_ScrapeSeen := 0
global G_ScrapeClosed := false
if A_IsCompiled || A_LineFile = A_ScriptFullPath
    StartBinder()
StartBinder() {
global
InitPaths()
LoadSettings()
LoadStats()
LoadUsage()
LoadTriggers()
G_Env := WebView2.CreateEnvironmentAsync(0, G_Root "\webview", "", EnsureLoader()).await()
G_Gui := Gui("-Caption +Resize +MinSize560x400", G_AppName)
G_Gui.BackColor := "111525"
G_Gui.OnEvent("Size", ResizeMain)
G_Gui.OnEvent("Close", (*) => HideBinder())
OnMessage(0x83, HideTopResizeBorder)
MonitorGetWorkArea(MonitorGetPrimary(), &left, &top, &right, &bottom)
scale := A_ScreenDPI / 96
width := Min(1220, Floor((right - left) / scale) - 24)
height := Min(790, Floor((bottom - top) / scale) - 24)
G_Gui.Show("w" width " h" height " Center")
ApplyWindowFrameFix(G_Gui.Hwnd)
G_Ctrl := WebView2.Create(G_Gui.Hwnd, , G_Env)
G_Core := G_Ctrl.CoreWebView2
LockWebView(G_Core, G_Ctrl)
PrepareBinderView(G_Core, "index")
G_Core.add_WebMessageReceived(OnWebMessage)
G_Core.Navigate("https://binder.local/ui/index.html?v=" G_BuildTag)
G_Ctrl.Fill()
CreateOverlay()
RegisterAllHotstrings()
SetupTray()
Hotkey("F8", (*) => ToggleBinder())
if !RegisterOverlayHotkey(G_OverlayHotkey) {
for _, fallback in ["F7", "F6", "Ctrl+F7"] {
if RegisterOverlayHotkey(fallback)
break
}
}
for _, kind in ["toggle", "point", "panel"] {
if !RegisterTuneHotkey(kind, TuneHotkeyValue(kind))
RegisterTuneHotkey(kind, TuneDefaultHotkey(kind))
}
CleanupUpdateLeftovers()
StartupUpdateCheck()
OnMessage(0x218, OnUpdatePowerBroadcast)
StartupWeaponsFetch()
OnExit(OnBinderExit)
}
OnBinderExit(*) {
OnMessage(0x83, HideTopResizeBorder, 0)
StopTune(false)
SetTimer(ScrapeTimeout, 0)
CloseScrapeView()
SaveOverlayPosition(false)
SaveState()
}
InitPaths() {
global G_Root, G_UiDir, G_TriggerFile, G_MaleTriggerFile, G_FemaleTriggerFile
global G_CustomTriggerFile, G_DeletedTriggerFile
global G_StatsFile, G_UsageFile, G_SettingsFile, G_PunishmentFile
if A_IsCompiled {
profile := EnvGet("RUKIA_BINDER_PROFILE")
G_Root := profile != "" ? profile : A_AppData "\Binder"
G_UiDir := G_Root "\ui"
DirCreate(G_UiDir)
DirCreate(G_UiDir "\assets")
DirCreate(G_UiDir "\assets\fonts")
DirCreate(G_Root "\data")
FileInstall("..\ui\index.html", G_UiDir "\index.html", 1)
FileInstall("..\ui\overlay.html", G_UiDir "\overlay.html", 1)
FileInstall("..\ui\theme.css", G_UiDir "\theme.css", 1)
FileInstall("..\ui\design.css", G_UiDir "\design.css", 1)
FileInstall("..\ui\overlay.css", G_UiDir "\overlay.css", 1)
FileInstall("..\ui\scraper.js", G_UiDir "\scraper.js", 1)
FileInstall("..\ui\assets\rukia.png", G_UiDir "\assets\rukia.png", 1)
FileInstall("..\ui\assets\rukia_side.png", G_UiDir "\assets\rukia_side.png", 1)
FileInstall("..\ui\assets\fonts\Unbounded.woff2", G_UiDir "\assets\fonts\Unbounded.woff2", 1)
FileInstall("..\ui\assets\fonts\Onest.woff2", G_UiDir "\assets\fonts\Onest.woff2", 1)
FileInstall("..\ui\assets\fonts\IBMPlexMono-Regular.woff2", G_UiDir "\assets\fonts\IBMPlexMono-Regular.woff2", 1)
FileInstall("..\ui\assets\fonts\IBMPlexMono-Medium.woff2", G_UiDir "\assets\fonts\IBMPlexMono-Medium.woff2", 1)
for oldAsset in ["gasai.png", "yuno.png", "doll.png", "rukia_full.png"]
try FileDelete(G_UiDir "\assets\" oldAsset)
for oldFont in ["RussoOne-Regular", "IBMPlexSans-Regular", "IBMPlexSans-Medium", "IBMPlexSans-SemiBold"]
try FileDelete(G_UiDir "\assets\fonts\" oldFont ".woff2")
if !FileExist(G_Root "\data\triggers.txt") {
FileInstall("..\data\triggers.txt", G_Root "\data\triggers.txt", 0)
}
if !FileExist(G_Root "\data\triggers_female.txt") {
FileInstall("..\data\triggers_female.txt", G_Root "\data\triggers_female.txt", 0)
}
if !FileExist(G_Root "\data\items.json") {
FileInstall("..\data\items.json", G_Root "\data\items.json", 0)
}
if !FileExist(G_Root "\data\rules.json") {
FileInstall("..\data\rules.json", G_Root "\data\rules.json", 0)
}
FileInstall("..\data\guide.json", G_Root "\data\guide.json", 1)
FileInstall("..\data\triggers.txt", G_Root "\data\triggers.default.txt", 1)
FileInstall("..\data\triggers_female.txt", G_Root "\data\triggers_female.default.txt", 1)
} else {
G_Root := A_ScriptDir "\.."
G_UiDir := G_Root "\ui"
}
DirCreate(G_Root "\data")
G_MaleTriggerFile := G_Root "\data\triggers.txt"
G_FemaleTriggerFile := G_Root "\data\triggers_female.txt"
SelectTriggerFiles()
G_StatsFile := G_Root "\data\stats.csv"
G_UsageFile := G_Root "\data\usage.tsv"
G_SettingsFile := G_Root "\data\settings.ini"
G_PunishmentFile := G_Root "\data\punishments.txt"
}
SelectTriggerFiles() {
global G_Root, G_Gender, G_TriggerFile, G_MaleTriggerFile, G_FemaleTriggerFile
global G_CustomTriggerFile, G_DeletedTriggerFile
if G_Gender = "female" {
G_TriggerFile := G_FemaleTriggerFile
G_CustomTriggerFile := G_Root "\data\custom_triggers_female.tsv"
G_DeletedTriggerFile := G_Root "\data\deleted_triggers_female.txt"
} else {
G_TriggerFile := G_MaleTriggerFile
G_CustomTriggerFile := G_Root "\data\custom_triggers.tsv"
G_DeletedTriggerFile := G_Root "\data\deleted_triggers.txt"
}
}
EnsureLoader() {
if !A_IsCompiled
return A_ScriptDir "\lib\WebView2\64bit\WebView2Loader.dll"
global G_Root
loader := G_Root "\WebView2Loader-" G_BuildTag ".dll"
if !FileExist(loader)
FileInstall("lib\WebView2\64bit\WebView2Loader.dll", loader, 1)
return loader
}
BinderPage(uri, page) {
    return RegExMatch(uri, "^https://binder\.local/ui/" page "\.html(?:[?#]|$)")
}
PrepareBinderView(core, page) {
    global G_Root
    ; Allow same-origin UI/data requests and deny cross-origin reads of the local profile.
    core.SetVirtualHostNameToFolderMapping("binder.local", G_Root, 0)
    core.add_NavigationStarting((_, args) => args.Cancel := !BinderPage(args.Uri, page))
    core.add_NewWindowRequested((_, args) => args.Handled := true)
    core.AddScriptToExecuteOnDocumentCreatedAsync(BridgeScript()).await()
}
BridgeScript() {
return "
    (
    (() => {
    if (location.origin !== 'https://binder.local') return;
    window.BinderHost = {
      send: function(message) {
        try { chrome.webview.postMessage(typeof message === 'string' ? message : JSON.stringify(message)); } catch (_) {}
      },
      copy: function(text) {
        return new Promise((resolve, reject) => {
          const id = String(++clipboardRequest);
          const timer = setTimeout(() => {
            clipboardCallbacks.delete(id);
            reject(new Error('Clipboard response timed out'));
          }, 3000);
          clipboardCallbacks.set(id, ok => {
            clearTimeout(timer);
            if (ok) resolve(); else reject(new Error('Clipboard is unavailable'));
          });
          this.send({cmd:'copyText', id, text:String(text)});
        });
      },
      on: function(handler) {
        window.addEventListener('binder-message', function(event) { handler(event.detail); });
      }
    };
    const clipboardCallbacks = new Map();
    let clipboardRequest = 0;
    if (window.chrome && window.chrome.webview) {
      window.chrome.webview.addEventListener('message', function(event) {
        var payload = event.data;
        if (typeof payload === 'string') { try { payload = JSON.parse(payload); } catch (_) {} }
        if (payload?.type === 'clipboardResult') {
          const callback = clipboardCallbacks.get(payload.id);
          clipboardCallbacks.delete(payload.id);
          callback?.(payload.ok);
        } else {
          window.dispatchEvent(new CustomEvent('binder-message', { detail: payload }));
        }
      });
    }
    })();
)"
}
LockWebView(core, ctrl := 0) {
try core.Settings.AreDefaultContextMenusEnabled := false
try core.Settings.AreDevToolsEnabled := false
try core.Settings.AreBrowserAcceleratorKeysEnabled := false
try core.Settings.IsZoomControlEnabled := false
if ctrl
try ctrl.DefaultBackgroundColor := 0xFF111525
}
ResizeMain(guiObj, minMax, width, height) {
global G_Ctrl
if G_Ctrl && width > 0 && height > 0
G_Ctrl.Fill()
}
ResizeOverlay(guiObj, minMax, width, height) {
global G_OverlayCtrl
if G_OverlayCtrl && width > 0 && height > 0
G_OverlayCtrl.Fill()
}
OverlayDimensions(size := "") {
global G_OverlaySize
size := NormalizeOverlaySize(size = "" ? G_OverlaySize : size)
if size = "compact"
return Map("width", 500, "height", 340)
if size = "large"
return Map("width", 760, "height", 500)
return Map("width", 620, "height", 410)
}
NormalizeOverlaySize(value) {
value := StrLower(Trim(value))
return value = "compact" || value = "large" ? value : "normal"
}
CreateOverlay() {
global G_AppName, G_Env, G_Root, G_OverlayGui, G_OverlayCtrl, G_OverlayCore
dims := OverlayDimensions()
G_OverlayGui := Gui("-Caption +AlwaysOnTop +ToolWindow", G_AppName " — быстрое меню")
G_OverlayGui.BackColor := "101322"
G_OverlayGui.OnEvent("Size", ResizeOverlay)
G_OverlayGui.OnEvent("Close", (*) => HideOverlay())
G_OverlayGui.Show("x-4200 y-4200 w" dims["width"] " h" dims["height"] " NoActivate")
G_OverlayCtrl := WebView2.Create(G_OverlayGui.Hwnd, , G_Env)
G_OverlayCore := G_OverlayCtrl.CoreWebView2
LockWebView(G_OverlayCore, G_OverlayCtrl)
PrepareBinderView(G_OverlayCore, "overlay")
G_OverlayCore.add_WebMessageReceived(OnOverlayMessage)
G_OverlayCore.Navigate("https://binder.local/ui/overlay.html?v=" G_BuildTag)
G_OverlayCtrl.Fill()
ApplyOverlayWindowSettings(false)
G_OverlayGui.Hide()
}
ApplyOverlayWindowSettings(resize := true) {
global G_OverlayGui, G_OverlayOpacity
if !G_OverlayGui
return
if resize {
dims := OverlayDimensions()
try WinMove(, , dims["width"], dims["height"], "ahk_id " G_OverlayGui.Hwnd)
}
try WinSetTransparent(Round(255 * G_OverlayOpacity / 100), "ahk_id " G_OverlayGui.Hwnd)
}
SetupTray() {
A_TrayMenu.Delete()
A_TrayMenu.Add("Открыть Rukia Binder", (*) => ShowBinder())
A_TrayMenu.Add("Открыть быстрое меню", (*) => ShowOverlay())
A_TrayMenu.Add("Включить / выключить триггеры", (*) => ToggleEnabled())
A_TrayMenu.Add("Проверить обновления", (*) => (ShowBinder(), CheckForUpdate(false)))
A_TrayMenu.Add()
A_TrayMenu.Add("Выход", (*) => ExitApp())
A_TrayMenu.Default := "Открыть Rukia Binder"
A_TrayMenu.ClickCount := 1
A_IconTip := "Rukia Binder — F8 открыть"
}
ShowBinder() {
global G_Gui, G_Core
minimized := DllCall("IsIconic", "ptr", G_Gui.Hwnd)
reopened := minimized || !DllCall("IsWindowVisible", "ptr", G_Gui.Hwnd)
if minimized
DllCall("ShowWindow", "ptr", G_Gui.Hwnd, "int", 9)
else
G_Gui.Show()
WinActivate("ahk_id " G_Gui.Hwnd)
if reopened && G_Core
try G_Core.PostWebMessageAsString('{"type":"windowShown"}')
if !G_UpdatePoll.last || UpdateClock() - G_UpdatePoll.last >= 60000
ScheduleUpdateCheck(250)
}
HideTopResizeBorder(wParam, lParam, msg, hwnd) {
global G_Gui
if !wParam || !IsSet(G_Gui) || !IsObject(G_Gui)
return
try {
if hwnd != G_Gui.Hwnd
return
} catch {
return
}
top := NumGet(lParam, 4, "int")
DllCall("DefWindowProc", "ptr", hwnd, "uint", msg, "ptr", wParam, "ptr", lParam, "ptr")
if !DllCall("IsZoomed", "ptr", hwnd)
NumPut("int", top, lParam, 4)
return 0
}
ApplyWindowFrameFix(hwnd) {
DllCall("SetWindowPos", "ptr", hwnd, "ptr", 0, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x27)
color := Buffer(4)
NumPut("uint", 0xFFFFFFFE, color)
try DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "uint", 34, "ptr", color, "uint", 4)
}
HideBinder() {
global G_Gui, G_Core, G_TunePanelShown
G_TunePanelShown := false
G_Gui.Hide()
if G_Core
try G_Core.PostWebMessageAsString('{"type":"windowHidden"}')
}
ToggleBinder() {
global G_Gui
if DllCall("IsWindowVisible", "ptr", G_Gui.Hwnd) && WinActive("ahk_id " G_Gui.Hwnd)
HideBinder()
else
ShowBinder()
}
ShowOverlay() {
global G_OverlayGui, G_OverlayX, G_OverlayY
if !G_OverlayGui
return
dims := OverlayDimensions()
options := "w" dims["width"] " h" dims["height"]
if G_OverlayX > -5000 && G_OverlayY > -5000 && (G_OverlayX != -1 || G_OverlayY != -1)
options .= " x" Round(G_OverlayX) " y" Round(G_OverlayY)
else
options .= " Center"
G_OverlayGui.Show(options)
ApplyOverlayWindowSettings(false)
WinActivate("ahk_id " G_OverlayGui.Hwnd)
PushOverlayState()
}
HideOverlay(savePosition := true) {
global G_OverlayGui
if !G_OverlayGui
return
if savePosition
SaveOverlayPosition(true)
G_OverlayGui.Hide()
}
SaveOverlayPosition(writeSettings := true) {
global G_OverlayGui, G_OverlayX, G_OverlayY
if !G_OverlayGui || !DllCall("IsWindowVisible", "ptr", G_OverlayGui.Hwnd)
return
try WinGetPos(&G_OverlayX, &G_OverlayY, , , "ahk_id " G_OverlayGui.Hwnd)
if writeSettings
SaveSettings()
}
ToggleOverlay(*) {
global G_OverlayGui
if G_OverlayGui && DllCall("IsWindowVisible", "ptr", G_OverlayGui.Hwnd)
HideOverlay()
else
ShowOverlay()
}
DragOverlay() {
global G_OverlayGui
DllCall("ReleaseCapture")
PostMessage(0xA1, 2, , , "ahk_id " G_OverlayGui.Hwnd)
}
OpenBinderSection(view, query := "") {
global G_Core
HideOverlay()
ShowBinder()
if G_Core
try G_Core.PostWebMessageAsString(JsonDump(Map("type", "navigate", "view", view, "query", query)))
}
RestartBinder() {
SaveState()
try Run('"' A_ScriptFullPath '"')
catch {
PushSystemResult(false, "Не удалось перезапустить биндер")
return
}
ExitApp()
}
PushSystemResult(ok, message) {
global G_Core
if G_Core
try G_Core.PostWebMessageAsString(JsonDump(Map("type", "systemResult", "ok", ok ? 1 : 0, "message", message)))
}
DragBinder() {
global G_Gui
DllCall("ReleaseCapture")
PostMessage(0xA1, 2, , , "ahk_id " G_Gui.Hwnd)
}
GoalForToday() {
global G_DailyGoal, G_DailyGoals
keys := ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
key := keys[A_WDay]
return G_DailyGoals.Has(key) ? G_DailyGoals[key] : G_DailyGoal
}
ApplyDailyGoals(spec) {
global G_DailyGoal, G_DailyGoals
allowed := Map("mon", 1, "tue", 1, "wed", 1, "thu", 1, "fri", 1, "sat", 1, "sun", 1)
for _, part in StrSplit(spec, ";") {
pair := StrSplit(Trim(part), "=")
if pair.Length < 2
continue
key := Trim(pair[1])
if !allowed.Has(key)
continue
G_DailyGoals[key] := Max(1, Min(9999, Round(pair[2] + 0)))
}
G_DailyGoal := GoalForToday()
}
LoadSettings() {
global G_PasteTriggers
global G_SettingsFile, G_Enabled, G_DailyGoal, G_DailyGoals, G_Discord, G_GaDiscord, G_ZgaDiscord
global G_Gender
global G_PunishmentFile, G_PunishmentCommands, G_PunishmentCooldown
global G_OverlayHotkey, G_OverlayHotkeyAhk, G_OverlaySize, G_OverlayOpacity, G_OverlayX, G_OverlayY
G_Enabled := IniRead(G_SettingsFile, "binder", "enabled", "1") = "1"
G_PasteTriggers := IniRead(G_SettingsFile, "binder", "pasteTriggers", "0") = "1"
G_Gender := StrLower(Trim(IniRead(G_SettingsFile, "binder", "gender", "male"))) = "female" ? "female" : "male"
SelectTriggerFiles()
G_DailyGoal := Max(1, Min(9999, NumberOr(IniRead(G_SettingsFile, "binder", "dailyGoal", "250"), 250)))
G_DailyGoals := Map()
for _, day in ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
G_DailyGoals[day] := Max(1, Min(9999, NumberOr(IniRead(G_SettingsFile, "goals", day, G_DailyGoal), G_DailyGoal)))
G_DailyGoal := GoalForToday()
G_Discord := IniRead(G_SettingsFile, "binder", "discord", "")
G_GaDiscord := IniRead(G_SettingsFile, "binder", "gadis", "")
G_ZgaDiscord := IniRead(G_SettingsFile, "binder", "zgadis", "")
parsedOverlayHotkey := NormalizeHotkey(IniRead(G_SettingsFile, "overlay", "hotkey", "F7"))
if !parsedOverlayHotkey
parsedOverlayHotkey := NormalizeHotkey("F7")
G_OverlayHotkey := parsedOverlayHotkey["display"]
G_OverlayHotkeyAhk := parsedOverlayHotkey["ahk"]
G_OverlaySize := NormalizeOverlaySize(IniRead(G_SettingsFile, "overlay", "size", "normal"))
G_OverlayOpacity := Max(72, Min(100, Round(NumberOr(IniRead(G_SettingsFile, "overlay", "opacity", "96"), 96))))
G_OverlayX := NumberOr(IniRead(G_SettingsFile, "overlay", "x", "-1"), -1)
G_OverlayY := NumberOr(IniRead(G_SettingsFile, "overlay", "y", "-1"), -1)
G_PunishmentCooldown := Max(0.5, Min(300, NumberOr(IniRead(G_SettingsFile, "punishments", "cooldown", "3"), 3)))
LoadTuneSettings()
LoadUpdateSettings()
if FileExist(G_PunishmentFile)
try G_PunishmentCommands := NormalizePunishmentCommands(FileRead(G_PunishmentFile, "UTF-8"))
}
NumberOr(value, fallback) => IsNumber(value) ? value + 0 : fallback
SaveSettings() {
global G_SettingsFile, G_Enabled, G_DailyGoal, G_DailyGoals, G_Discord, G_GaDiscord, G_ZgaDiscord
global G_Gender
global G_PunishmentFile, G_PunishmentCommands, G_PunishmentCooldown
global G_OverlayHotkey, G_OverlaySize, G_OverlayOpacity, G_OverlayX, G_OverlayY
IniWrite(G_Enabled ? "1" : "0", G_SettingsFile, "binder", "enabled")
IniWrite(G_Gender, G_SettingsFile, "binder", "gender")
IniWrite(G_DailyGoal, G_SettingsFile, "binder", "dailyGoal")
for day, value in G_DailyGoals
IniWrite(value, G_SettingsFile, "goals", day)
IniWrite(G_Discord, G_SettingsFile, "binder", "discord")
IniWrite(G_GaDiscord, G_SettingsFile, "binder", "gadis")
IniWrite(G_ZgaDiscord, G_SettingsFile, "binder", "zgadis")
try IniDelete(G_SettingsFile, "login")
IniWrite(G_OverlayHotkey, G_SettingsFile, "overlay", "hotkey")
IniWrite(G_OverlaySize, G_SettingsFile, "overlay", "size")
IniWrite(G_OverlayOpacity, G_SettingsFile, "overlay", "opacity")
IniWrite(Round(G_OverlayX), G_SettingsFile, "overlay", "x")
IniWrite(Round(G_OverlayY), G_SettingsFile, "overlay", "y")
IniWrite(G_PunishmentCooldown, G_SettingsFile, "punishments", "cooldown")
SaveTuneSettings()
WriteTextFile(G_PunishmentFile, G_PunishmentCommands)
}
EmptyStatRow() {
return Map("reports", 0, "replies", 0, "commands", 0, "teleports", 0, "activations", 0)
}
TodayKey() {
return FormatTime(, "yyyy-MM-dd")
}
EnsureToday() {
global G_Daily
day := TodayKey()
if !G_Daily.Has(day)
G_Daily[day] := EmptyStatRow()
return G_Daily[day]
}
LoadStats() {
global G_StatsFile, G_Daily
G_Daily := Map()
if FileExist(G_StatsFile) {
for line in StrSplit(FileRead(G_StatsFile, "UTF-8"), "`n", "`r") {
if (line = "" || SubStr(line, 1, 4) = "date")
continue
col := StrSplit(line, ",")
if col.Length < 6 || !RegExMatch(col[1], "^\d{4}-\d{2}-\d{2}$")
continue
if !IsInteger(col[2]) || !IsInteger(col[3]) || !IsInteger(col[4]) || !IsInteger(col[5]) || !IsInteger(col[6])
continue
G_Daily[col[1]] := Map(
"reports", col[2] + 0,
"replies", col[3] + 0,
"commands", col[4] + 0,
"teleports", col[5] + 0,
"activations", col[6] + 0)
}
}
EnsureToday()
}
LoadUsage() {
global G_UsageFile, G_Usage
G_Usage := Map()
if !FileExist(G_UsageFile)
return
for line in StrSplit(FileRead(G_UsageFile, "UTF-8"), "`n", "`r") {
col := StrSplit(line, "`t")
if col.Length >= 2 && col[1] != "" && IsInteger(col[2])
G_Usage[col[1]] := col[2] + 0
}
}
ScheduleSave() {
SetTimer(SaveState, -400)
}
SaveState() {
global G_Daily, G_Usage, G_StatsFile, G_UsageFile
stats := "date,reports,replies,commands,teleports,activations`r`n"
for day, row in G_Daily
stats .= day "," row["reports"] "," row["replies"] "," row["commands"] "," row["teleports"] "," row["activations"] "`r`n"
WriteTextFile(G_StatsFile, stats)
usage := ""
for trigger, count in G_Usage
usage .= StrReplace(trigger, "`t", " ") "`t" count "`r`n"
WriteTextFile(G_UsageFile, usage)
}
WriteTextFile(path, text, encoding := "UTF-8") {
    temp := path "." DllCall("GetCurrentProcessId", "uint") ".tmp"
    try {
        file := FileOpen(temp, "w", encoding)
        try file.Write(text)
        finally file.Close()
        FileMove(temp, path, true)
        return true
    } catch {
        try FileDelete(temp)
        return false
    }
}
KnownSection(text) {
static sections := Map(
"Телепорты", 1, "Команды", 1, "Предметы", 1, "Локации", 1,
"Навыки", 1, "Информация", 1, "Адм Ответы", 1, "asms", 1,
"БП", 1, "Англ", 1, "Прочее", 1, "Наказания", 1,
"Приветствие", 1, "Discord", 1)
return sections.Has(text)
}
LoadTriggers() {
global G_TriggerFile, G_Triggers, G_CustomTriggers, G_DeletedTriggers
G_Triggers := []
LoadTriggerChanges()
if !FileExist(G_TriggerFile) {
for trigger, item in G_CustomTriggers {
if !G_DeletedTriggers.Has(trigger)
G_Triggers.Push(item)
}
return
}
current := "Прочее"
latest := Map()
latest.CaseSense := "Off"
order := []
for rawLine in StrSplit(FileRead(G_TriggerFile, "UTF-8"), "`n", "`r") {
line := Trim(rawLine)
if (SubStr(line, 1, 1) = ";") {
heading := Trim(SubStr(line, 2))
if KnownSection(heading)
current := heading
continue
}
if RegExMatch(line, "^:[^:]*:([^:]+)::(.*)$", &m) {
trigger := Trim(m[1])
if trigger = ""
continue
item := Map("trigger", trigger, "text", m[2], "category", current)
if !latest.Has(trigger)
order.Push(trigger)
latest[trigger] := item
}
}
for _, trigger in order {
if G_DeletedTriggers.Has(trigger)
continue
G_Triggers.Push(G_CustomTriggers.Has(trigger) ? G_CustomTriggers[trigger] : latest[trigger])
}
for trigger, item in G_CustomTriggers {
if !latest.Has(trigger) && !G_DeletedTriggers.Has(trigger)
G_Triggers.Push(item)
}
}
LoadTriggerChanges() {
global G_CustomTriggerFile, G_DeletedTriggerFile, G_CustomTriggers, G_DeletedTriggers
G_CustomTriggers := Map()
G_DeletedTriggers := Map()
G_CustomTriggers.CaseSense := "Off"
G_DeletedTriggers.CaseSense := "Off"
if FileExist(G_CustomTriggerFile) {
for rawLine in StrSplit(FileRead(G_CustomTriggerFile, "UTF-8"), "`n", "`r") {
if Trim(rawLine) = ""
continue
col := StrSplit(rawLine, "`t")
if col.Length < 3
continue
trigger := JsonUnescape(col[1])
category := JsonUnescape(col[2])
text := JsonUnescape(Join(ArraySlice(col, 3), "`t"))
if IsValidTriggerName(trigger) && text != ""
G_CustomTriggers[trigger] := Map("trigger", trigger, "text", text, "category", category != "" ? category : "Прочее")
}
}
if FileExist(G_DeletedTriggerFile) {
for rawLine in StrSplit(FileRead(G_DeletedTriggerFile, "UTF-8"), "`n", "`r") {
trigger := JsonUnescape(Trim(rawLine))
if IsValidTriggerName(trigger)
G_DeletedTriggers[trigger] := 1
}
}
}
ArraySlice(items, first) {
out := []
Loop Max(0, items.Length - first + 1)
out.Push(items[first + A_Index - 1])
return out
}
SaveTriggerChanges() {
global G_CustomTriggerFile, G_DeletedTriggerFile, G_CustomTriggers, G_DeletedTriggers
custom := ""
for trigger, item in G_CustomTriggers
custom .= JsonEscape(trigger) "`t" JsonEscape(item["category"]) "`t" JsonEscape(item["text"]) "`r`n"
deleted := ""
for trigger, _ in G_DeletedTriggers
deleted .= JsonEscape(trigger) "`r`n"
return WriteTextFile(G_CustomTriggerFile, custom) && WriteTextFile(G_DeletedTriggerFile, deleted)
}
IsValidTriggerName(trigger) {
return trigger != "" && StrLen(trigger) <= 80 && !RegExMatch(trigger, "[:\r\n\t]")
}
SaveTriggerFromMessage(raw) {
global G_CustomTriggers, G_DeletedTriggers
trigger := Trim(JsonStringField(raw, "trigger"))
original := Trim(JsonStringField(raw, "original"))
if original = ""
original := Trim(JsonStringField(raw, "originalTrigger"))
category := Trim(JsonStringField(raw, "category"))
text := JsonStringField(raw, "text")
if !IsValidTriggerName(trigger) {
PushTriggerResult(false, "Триггер должен быть короче 80 символов и не содержать двоеточие, табуляцию или перенос строки")
return
}
if text = "" {
PushTriggerResult(false, "Текст триггера не может быть пустым")
return
}
if StrLen(category) > 60 || RegExMatch(category, "[\r\n\t]")
category := "Прочее"
if category = ""
category := "Прочее"
if original != "" && original != trigger {
if G_CustomTriggers.Has(original)
G_CustomTriggers.Delete(original)
if IsValidTriggerName(original)
G_DeletedTriggers[original] := 1
}
G_CustomTriggers[trigger] := Map("trigger", trigger, "text", text, "category", category)
if G_DeletedTriggers.Has(trigger)
G_DeletedTriggers.Delete(trigger)
ApplyTriggerChanges("Триггер сохранён")
}
DeleteTriggerFromMessage(raw) {
global G_CustomTriggers, G_DeletedTriggers
trigger := Trim(JsonStringField(raw, "trigger"))
if !IsValidTriggerName(trigger) {
PushTriggerResult(false, "Не удалось определить триггер")
return
}
if G_CustomTriggers.Has(trigger)
G_CustomTriggers.Delete(trigger)
G_DeletedTriggers[trigger] := 1
ApplyTriggerChanges("Триггер удалён. Исходная база сохранена")
}
ResetTriggerChanges() {
global G_CustomTriggerFile, G_DeletedTriggerFile, G_CustomTriggers, G_DeletedTriggers
G_CustomTriggers := Map()
G_DeletedTriggers := Map()
saved := SaveTriggerChanges()
LoadTriggers()
RegisterAllHotstrings()
PushState(true)
PushOverlayState()
PushTriggerResult(saved, saved ? "Пользовательские изменения сброшены" : "Не удалось сбросить изменения")
}
ApplyTriggerChanges(message) {
saved := SaveTriggerChanges()
LoadTriggers()
RegisterAllHotstrings()
PushState(true)
PushOverlayState()
PushTriggerResult(saved, saved ? message : "Не удалось сохранить изменения. Проверьте доступ к файлам триггеров")
}
PushTriggerResult(ok, message) {
global G_Core
if G_Core
try G_Core.PostWebMessageAsString(JsonDump(Map("type", "triggerResult", "ok", ok ? 1 : 0, "message", message)))
}
RegisterAllHotstrings() {
global G_Triggers, G_Hotstrings, G_Gui, G_Enabled
UnregisterAllHotstrings()
HotIfWinNotActive("ahk_id " G_Gui.Hwnd)
for _, item in G_Triggers {
key := ":?:" item["trigger"]
callback := TriggerFired.Bind(item)
try {
Hotstring(key, callback, G_Enabled ? "On" : "Off")
G_Hotstrings.Push(key)
}
}
HotIf()
}
UnregisterAllHotstrings() {
global G_Hotstrings, G_Gui
if !G_Gui
return
HotIfWinNotActive("ahk_id " G_Gui.Hwnd)
for _, key in G_Hotstrings
try Hotstring(key, , "Off")
HotIf()
G_Hotstrings := []
}
SetTriggersEnabled(enabled) {
global G_Enabled, G_Hotstrings, G_Gui
G_Enabled := enabled ? true : false
HotIfWinNotActive("ahk_id " G_Gui.Hwnd)
for _, key in G_Hotstrings
try Hotstring(key, , G_Enabled ? "On" : "Off")
HotIf()
SaveSettings()
PushState(false)
PushOverlayState()
}
SetTriggerGender(gender) {
global G_Gender
gender := StrLower(Trim(gender)) = "female" ? "female" : "male"
if G_Gender = gender {
PushState(true)
return
}
G_Gender := gender
SelectTriggerFiles()
LoadTriggers()
RegisterAllHotstrings()
SaveSettings()
PushState(true)
PushOverlayState()
PushSystemResult(true, gender = "female" ? "Включён женский род триггеров" : "Включён мужской род триггеров")
}
ToggleEnabled() {
global G_Enabled
SetTriggersEnabled(!G_Enabled)
}
CanonicalHotkeyBase(token) {
switch token {
case "insert", "ins": return Map("display", "Insert", "ahk", "Insert", "plain", 1)
case "delete", "del": return Map("display", "Delete", "ahk", "Delete", "plain", 0)
case "home": return Map("display", "Home", "ahk", "Home", "plain", 0)
case "end": return Map("display", "End", "ahk", "End", "plain", 0)
case "pageup", "pgup": return Map("display", "PageUp", "ahk", "PgUp", "plain", 0)
case "pagedown", "pgdn": return Map("display", "PageDown", "ahk", "PgDn", "plain", 0)
case "up", "arrowup": return Map("display", "Up", "ahk", "Up", "plain", 0)
case "down", "arrowdown": return Map("display", "Down", "ahk", "Down", "plain", 0)
case "left", "arrowleft": return Map("display", "Left", "ahk", "Left", "plain", 0)
case "right", "arrowright": return Map("display", "Right", "ahk", "Right", "plain", 0)
case "pause", "pausebreak": return Map("display", "Pause", "ahk", "Pause", "plain", 1)
case "scrolllock": return Map("display", "ScrollLock", "ahk", "ScrollLock", "plain", 1)
case "printscreen", "prtsc": return Map("display", "PrintScreen", "ahk", "PrintScreen", "plain", 0)
case "appskey", "menu": return Map("display", "Menu", "ahk", "AppsKey", "plain", 0)
case "numpadadd": return Map("display", "NumpadAdd", "ahk", "NumpadAdd", "plain", 0)
case "numpadsub": return Map("display", "NumpadSub", "ahk", "NumpadSub", "plain", 0)
case "numpadmult": return Map("display", "NumpadMult", "ahk", "NumpadMult", "plain", 0)
case "numpaddiv": return Map("display", "NumpadDiv", "ahk", "NumpadDiv", "plain", 0)
case "numpaddot": return Map("display", "NumpadDot", "ahk", "NumpadDot", "plain", 0)
case "numpadenter": return Map("display", "NumpadEnter", "ahk", "NumpadEnter", "plain", 0)
}
if RegExMatch(token, "^f(?:[1-9]|1\d|2[0-4])$")
return Map("display", StrUpper(token), "ahk", StrUpper(token), "plain", 1)
if RegExMatch(token, "^numpad[0-9]$")
return Map("display", "Numpad" SubStr(token, -1), "ahk", "Numpad" SubStr(token, -1), "plain", 0)
if RegExMatch(token, "^[a-z0-9]$")
return Map("display", StrUpper(token), "ahk", StrLower(token), "plain", 0)
return 0
}
NormalizeHotkey(value) {
value := Trim(value)
if value = ""
return 0
parts := StrSplit(value, "+")
modifiers := Map()
base := 0
for _, rawPart in parts {
token := StrLower(StrReplace(Trim(rawPart), " ", ""))
if token = ""
return 0
modifier := ""
if token = "ctrl" || token = "control"
modifier := "ctrl"
else if token = "alt"
modifier := "alt"
else if token = "shift"
modifier := "shift"
else if token = "win" || token = "windows" || token = "meta"
modifier := "win"
if modifier != "" {
if modifiers.Has(modifier)
return 0
modifiers[modifier] := 1
continue
}
if base
return 0
base := CanonicalHotkeyBase(token)
if !base
return 0
}
if !base
return 0
if modifiers.Count = 0 && !base["plain"]
return 0
if modifiers.Count = 0 && base["display"] = "F8"
return 0
display := []
ahk := ""
if modifiers.Has("ctrl") {
display.Push("Ctrl")
ahk .= "^"
}
if modifiers.Has("alt") {
display.Push("Alt")
ahk .= "!"
}
if modifiers.Has("shift") {
display.Push("Shift")
ahk .= "+"
}
if modifiers.Has("win") {
display.Push("Win")
ahk .= "#"
}
display.Push(base["display"])
ahk .= base["ahk"]
return Map("display", Join(display, "+"), "ahk", ahk)
}
RegisterOverlayHotkey(value) {
global G_OverlayHotkey, G_OverlayHotkeyAhk, G_OverlayHotkeyRegistered
parsed := NormalizeHotkey(value)
if !parsed
return false
if TuneOwnsHotkey(parsed["ahk"])
return false
oldRegistered := G_OverlayHotkeyRegistered
if oldRegistered != ""
try Hotkey(oldRegistered, "Off")
try {
Hotkey(parsed["ahk"], ToggleOverlay, "On")
} catch {
if oldRegistered != ""
try Hotkey(oldRegistered, ToggleOverlay, "On")
return false
}
G_OverlayHotkey := parsed["display"]
G_OverlayHotkeyAhk := parsed["ahk"]
G_OverlayHotkeyRegistered := parsed["ahk"]
return true
}
TuneOwnsHotkey(ahk) {
global G_TuneHotkeyRegistered, G_TunePointHotkeyRegistered, G_TunePanelHotkeyRegistered
for _, taken in [G_TuneHotkeyRegistered, G_TunePointHotkeyRegistered, G_TunePanelHotkeyRegistered] {
if taken != "" && ahk = taken
return true
}
return false
}
TuneDefaultHotkey(kind) {
return kind = "toggle" ? "F9" : kind = "point" ? "Ctrl+F9" : "Ctrl+Shift+F9"
}
TuneHotkeyValue(kind) {
global G_TuneHotkey, G_TunePointHotkey, G_TunePanelHotkey
return kind = "toggle" ? G_TuneHotkey : kind = "point" ? G_TunePointHotkey : G_TunePanelHotkey
}
TuneLegacySections() {
return ["input", "cl" "icker"]
}
TuneIniRead(key, fallback) {
global G_SettingsFile
for _, section in ["tune", TuneLegacySections()*] {
value := IniRead(G_SettingsFile, section, key, Chr(1))
if value != Chr(1)
return value
}
return fallback
}
TuneHasLegacySection() {
global G_SettingsFile
for _, section in TuneLegacySections() {
if IniRead(G_SettingsFile, section, "hotkey", Chr(1)) != Chr(1)
return true
}
return false
}
LoadTuneSettings() {
global G_SettingsFile, G_TuneHotkey, G_TunePointHotkey, G_TunePanelHotkey, G_TuneHold, G_TuneInterval, G_TuneX, G_TuneY, G_TuneSound
for _, kind in ["toggle", "point", "panel"] {
key := kind = "toggle" ? "hotkey" : kind = "point" ? "pointHotkey" : "panelHotkey"
parsed := NormalizeHotkey(TuneIniRead(key, TuneDefaultHotkey(kind)))
value := parsed ? parsed["display"] : TuneDefaultHotkey(kind)
if kind = "toggle"
G_TuneHotkey := value
else if kind = "point"
G_TunePointHotkey := value
else
G_TunePanelHotkey := value
}
G_TuneHold := Max(1, Min(200, Round(NumberOr(TuneIniRead("hold", "20"), 20))))
G_TuneInterval := Max(1, Min(1000, Round(NumberOr(TuneIniRead("interval", "15"), 15))))
G_TuneX := Round(NumberOr(TuneIniRead("x", "-1"), -1))
G_TuneY := Round(NumberOr(TuneIniRead("y", "-1"), -1))
G_TuneSound := TuneIniRead("sound", "0") = "1"
if TuneHasLegacySection()
SaveTuneSettings()
}
SaveTuneSettings() {
global G_SettingsFile, G_TuneHotkey, G_TunePointHotkey, G_TunePanelHotkey, G_TuneHold, G_TuneInterval
global G_TuneX, G_TuneY, G_TuneSound
IniWrite(G_TuneHotkey, G_SettingsFile, "tune", "hotkey")
IniWrite(G_TunePointHotkey, G_SettingsFile, "tune", "pointHotkey")
IniWrite(G_TunePanelHotkey, G_SettingsFile, "tune", "panelHotkey")
IniWrite(G_TuneHold, G_SettingsFile, "tune", "hold")
IniWrite(G_TuneInterval, G_SettingsFile, "tune", "interval")
IniWrite(G_TuneX, G_SettingsFile, "tune", "x")
IniWrite(G_TuneY, G_SettingsFile, "tune", "y")
IniWrite(G_TuneSound ? "1" : "0", G_SettingsFile, "tune", "sound")
for _, section in TuneLegacySections()
try IniDelete(G_SettingsFile, section)
}
TuneHasPoint() {
global G_TuneX, G_TuneY
return G_TuneX >= 0 && G_TuneY >= 0
}
TuneSettingsPayload() {
global G_TuneHotkey, G_TunePointHotkey, G_TunePanelHotkey, G_TuneHold, G_TuneInterval
global G_TuneX, G_TuneY, G_TuneSound, G_TuneRunning
return Map(
"hotkey", G_TuneHotkey,
"pointHotkey", G_TunePointHotkey,
"panelHotkey", G_TunePanelHotkey,
"hold", G_TuneHold,
"interval", G_TuneInterval,
"x", G_TuneX,
"y", G_TuneY,
"hasPoint", TuneHasPoint() ? 1 : 0,
"sound", G_TuneSound ? 1 : 0,
"running", G_TuneRunning ? 1 : 0)
}
OpenTunePanel(*) {
global G_Gui, G_Core, G_TunePanelShown
if G_TunePanelShown && DllCall("IsWindowVisible", "ptr", G_Gui.Hwnd) {
G_TunePanelShown := false
HideBinder()
return
}
G_TunePanelShown := true
OpenBinderSection("settings", "__tune__")
}
RegisterTuneHotkey(kind, value) {
global G_TuneHotkey, G_TuneHotkeyRegistered, G_TunePointHotkey, G_TunePointHotkeyRegistered
global G_TunePanelHotkey, G_TunePanelHotkeyRegistered
global G_OverlayHotkeyRegistered
parsed := NormalizeHotkey(value)
if !parsed
return false
ahk := parsed["ahk"]
own := kind = "toggle" ? G_TuneHotkeyRegistered : kind = "point" ? G_TunePointHotkeyRegistered : G_TunePanelHotkeyRegistered
for _, taken in [G_OverlayHotkeyRegistered, G_TuneHotkeyRegistered, G_TunePointHotkeyRegistered, G_TunePanelHotkeyRegistered] {
if taken != "" && taken != own && ahk = taken
return false
}
callback := kind = "toggle" ? ToggleTune : kind = "point" ? SaveTunePoint : OpenTunePanel
if own != "" && own != ahk
try Hotkey("*" own, "Off")
try {
Hotkey("*" ahk, callback, "On")
} catch {
if own != ""
try Hotkey("*" own, callback, "On")
return false
}
if kind = "toggle" {
G_TuneHotkey := parsed["display"]
G_TuneHotkeyRegistered := ahk
} else if kind = "point" {
G_TunePointHotkey := parsed["display"]
G_TunePointHotkeyRegistered := ahk
} else {
G_TunePanelHotkey := parsed["display"]
G_TunePanelHotkeyRegistered := ahk
}
return true
}
IsBinderWindow(hwnd) {
global G_Gui, G_OverlayGui
return (G_Gui && hwnd = G_Gui.Hwnd) || (G_OverlayGui && hwnd = G_OverlayGui.Hwnd)
}
TuneSignal(on) {
global G_TuneSound
if G_TuneSound
SoundBeep(on ? 1200 : 700, 60)
}
SaveTunePoint(*) {
global G_TuneX, G_TuneY
CoordMode("Mouse", "Screen")
MouseGetPos(&x, &y)
G_TuneX := x
G_TuneY := y
SaveTuneSettings()
TuneSignal(true)
PushState(false)
}
ToggleTune(*) {
global G_TuneRunning
if G_TuneRunning
StopTune()
else
StartTune()
}
StartTune() {
global G_TuneRunning, G_TuneTarget, G_TuneLoopActive
if !TuneHasPoint() {
PushSystemResult(false, "Сначала задайте опорную точку")
TuneSignal(false)
return
}
target := WinExist("A")
if !target || IsBinderWindow(target) {
PushSystemResult(false, "Переключитесь в нужное окно и включите там")
TuneSignal(false)
return
}
G_TuneTarget := target
G_TuneRunning := true
DllCall("winmm\timeBeginPeriod", "uint", 1)
TuneSignal(true)
PushState(false)
if !G_TuneLoopActive
SetTimer(TuneLoop, -1)
}
StopTune(notify := true) {
global G_TuneRunning
if !G_TuneRunning
return
G_TuneRunning := false
if GetKeyState("LButton")
Send("{Click Up}")
DllCall("winmm\timeEndPeriod", "uint", 1)
if notify {
TuneSignal(false)
PushState(false)
}
}
TuneLoop() {
global G_TuneRunning, G_TuneTarget, G_TuneX, G_TuneY, G_TuneHold, G_TuneInterval, G_TuneLoopActive
G_TuneLoopActive := true
CoordMode("Mouse", "Screen")
while G_TuneRunning {
if !WinExist("ahk_id " G_TuneTarget) {
StopTune()
break
}
if !WinActive("ahk_id " G_TuneTarget) {
Sleep(50)
continue
}
Send("{Click " G_TuneX " " G_TuneY " Down}")
Sleep(G_TuneHold)
Send("{Click Up}")
Sleep(G_TuneInterval)
}
G_TuneLoopActive := false
}
ApplyTuneSettings(raw) {
global G_TuneHold, G_TuneInterval, G_TuneSound, G_TuneX, G_TuneY
ok := true
for _, pair in [["toggle", "hotkey"], ["point", "pointHotkey"], ["panel", "panelHotkey"]] {
requested := JsonStringField(raw, pair[2])
if requested != "" && !RegisterTuneHotkey(pair[1], requested)
ok := false
}
G_TuneHold := Max(1, Min(200, Round(JsonNumberField(raw, "hold", G_TuneHold))))
G_TuneInterval := Max(1, Min(1000, Round(JsonNumberField(raw, "interval", G_TuneInterval))))
G_TuneSound := Round(JsonNumberField(raw, "sound", G_TuneSound ? 1 : 0)) = 1
if Round(JsonNumberField(raw, "resetPoint", 0)) = 1 {
G_TuneX := -1
G_TuneY := -1
}
SaveTuneSettings()
PushState(false)
if ok
PushSystemResult(true, "Настройки сохранены")
else
PushSystemResult(false, "Не удалось назначить клавишу: она занята или не поддерживается. F8 занята биндером")
}
UpdateRepoValid(repo) {
return RegExMatch(repo, "^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$")
}
LoadUpdateSettings() {
global G_SettingsFile, G_UpdateRepo, G_UpdateAuto
repo := Trim(IniRead(G_SettingsFile, "update", "repo", G_UpdateRepo))
G_UpdateRepo := UpdateRepoValid(repo) ? repo : G_UpdateRepo
G_UpdateAuto := IniRead(G_SettingsFile, "update", "auto", "1") = "1"
}
SaveUpdateSettings() {
global G_SettingsFile, G_UpdateRepo, G_UpdateAuto
IniWrite(G_UpdateAuto ? "1" : "0", G_SettingsFile, "update", "auto")
}
UpdateSettingsPayload() {
global G_AppVersion, G_UpdateRepo, G_UpdateAuto, G_UpdateState, G_UpdateMessage
global G_UpdateLatest, G_UpdateNotes
return Map(
"version", G_AppVersion,
"repo", G_UpdateRepo,
"auto", G_UpdateAuto ? 1 : 0,
"compiled", A_IsCompiled ? 1 : 0,
"state", G_UpdateState,
"message", G_UpdateMessage,
"latest", G_UpdateLatest,
"notes", G_UpdateNotes)
}
SetUpdateStatus(stateName, message) {
global G_UpdateState, G_UpdateMessage
G_UpdateState := stateName
G_UpdateMessage := message
PushState(false)
}
ApplyUpdateSettings(raw) {
global G_UpdateAuto
G_UpdateAuto := Round(JsonNumberField(raw, "auto", G_UpdateAuto ? 1 : 0)) = 1
SaveUpdateSettings()
StartupUpdateCheck()
PushState(false)
}
CleanupUpdateLeftovers() {
if !A_IsCompiled
return
try FileDelete(A_ScriptFullPath ".old")
try FileDelete(A_ScriptFullPath ".download")
}
StartupUpdateCheck() {
    SetTimer(PeriodicUpdateCheck, 0)
    ScheduleUpdateCheck(550)
}
UpdateClock() => DllCall("GetTickCount64", "uint64")
ScheduleUpdateCheck(delay) {
    if G_UpdateAuto && A_IsCompiled {
        delay := Max(1, delay, G_UpdatePoll.notBefore - UpdateClock())
        SetTimer(PeriodicUpdateCheck, -Min(delay, 2147483647))
    }
}
PeriodicUpdateCheck() {
    if G_UpdateAuto
        CheckForUpdate(true)
}
OnUpdatePowerBroadcast(event, *) {
    if event = 0x12 ; PBT_APMRESUMEAUTOMATIC
        ScheduleUpdateCheck(1000)
}
NotifyUpdateAvailable(version) {
global G_Gui
static notified := ""
if notified = version
return
notified := version
if !(G_Gui && DllCall("IsWindowVisible", "ptr", G_Gui.Hwnd)) || DllCall("IsIconic", "ptr", G_Gui.Hwnd)
try TrayTip("Откройте биндер (F8), чтобы установить", "Вышла версия " version, "Iconi Mute")
}
GitHubRequest(url, accept, timeoutMs, headers := 0) {
    req := ComObject("WinHttp.WinHttpRequest.5.1")
    req.Open("GET", url, true)
    req.SetTimeouts(5000, 5000, 10000, 15000)
    req.SetRequestHeader("User-Agent", "RukiaBinder-Updater")
    req.SetRequestHeader("Accept", accept)
    if headers {
        for name, value in headers
            req.SetRequestHeader(name, value)
    }
    req.Option[12] := false ; Keep HTTPS on redirect.
    req.Send()
    deadline := A_TickCount + timeoutMs
    while !req.WaitForResponse(0) {
        if A_TickCount >= deadline {
            req.Abort()
            throw Error("GitHub request timed out")
        }
        Sleep(35)
    }
    return req
}
ReleaseAsset(release, repo, tag) {
    assets := release.Get("assets", "")
    if !(assets is Array)
        return 0
    for name in ["RukiaBinder.exe", "RukiaBinder1.exe"] {
        for asset in assets {
            if !(asset is Map) || asset.Get("name", "") != name || asset.Get("state", "") != "uploaded"
                continue
            url := "https://github.com/" repo "/releases/download/" tag "/" name
            size := asset.Get("size", 0)
            if asset.Get("browser_download_url", "") != url || !(size is Integer) || size < 1000000 || size > 100 * 1024 * 1024
                continue
            if RegExMatch(asset.Get("digest", ""), "i)^sha256:([a-f0-9]{64})$", &digest)
                return {url: url, size: size, sha: StrLower(digest[1])}
        }
    }
    return 0
}
FindNewestRelease(releases) {
    if !(releases is Array)
        throw Error("Unexpected GitHub response")
    newest := 0
    for release in releases {
        if !(release is Map) || release.Get("draft", false) || release.Get("prerelease", false)
            continue
        tag := release.Get("tag_name", "")
        if !RegExMatch(tag, "i)^v?(\d+(?:\.\d+){1,3})$", &match)
            continue
        if !newest || VerCompare(match[1], newest.version) > 0
            newest := { tag: tag, version: match[1], release: release }
    }
    return newest
}
UpdateCandidate(releases, repo, appVersion) {
    newest := FindNewestRelease(releases)
    if !newest
        return {state: "waiting", message: "GitHub пока не показывает опубликованных версий"}
    if VerCompare(newest.version, appVersion) <= 0
        return {state: "current", version: newest.version, message: "У вас последняя версия"}
    asset := ReleaseAsset(newest.release, repo, newest.tag)
    if !asset
        return {state: "waiting", message: "Версия " newest.version " опубликована. Жду EXE и контрольную сумму GitHub"}
    return {state: "available", version: newest.version, message: "Доступна версия " newest.version,
        asset: asset, notes: newest.release.Get("body", "")}
}
UpdateHeader(req, name) {
    try return req.GetResponseHeader(name)
    return ""
}
UpdateRetryDelay(failures, status := 0) {
    first := status = 403 || status = 429 ? 60000 : 15000
    return Min(300000, first * (2 ** Min(5, Max(0, failures - 1))))
}
UpdateServerDelay(retryAfter, remaining, reset, pollInterval, epoch) {
    seconds := Max(0, NumberOr(retryAfter, 0), NumberOr(pollInterval, 0))
    if remaining != "" && remaining = "0"
        seconds := Max(seconds, NumberOr(reset, 0) - epoch + 1)
    return Round(seconds * 1000)
}
UseUpdateCandidate(result) {
    global G_UpdateLatest, G_UpdateNotes, G_UpdateUrl, G_UpdateSha, G_UpdateSize
    G_UpdateLatest := result.version
    if result.state = "available" {
        G_UpdateUrl := result.asset.url
        G_UpdateSha := result.asset.sha
        G_UpdateSize := result.asset.size
        G_UpdateNotes := result.notes
    } else {
        G_UpdateNotes := G_UpdateUrl := G_UpdateSha := ""
        G_UpdateSize := 0
    }
    SetUpdateStatus(result.state, result.message)
    if result.state = "available"
        NotifyUpdateAvailable(result.version)
}
UpdateCheckFailed(silent, message) {
    ; A transient failure must not discard an already verified download.
    if G_UpdateUrl != "" {
        SetUpdateStatus("available", silent ? "Доступна версия " G_UpdateLatest : message)
    } else {
        SetUpdateStatus(silent ? "idle" : "error", silent ? "" : message)
    }
}
CheckForUpdate(silent := false) {
    if !A_IsCompiled {
        if !silent
            SetUpdateStatus("error", "Обновление работает только в собранном EXE")
        return
    }
    if G_UpdateState = "checking" || G_UpdateState = "downloading" || G_UpdateState = "restarting" {
        if silent
            ScheduleUpdateCheck(30000)
        return
    }
    if UpdateClock() < G_UpdatePoll.notBefore {
        if !silent
            UpdateCheckFailed(false, "GitHub ограничил частоту проверок. Повторите позже.")
        ScheduleUpdateCheck(1)
        return
    }
    SetTimer(PeriodicUpdateCheck, 0)
    G_UpdatePoll.last := UpdateClock()
    SetUpdateStatus("checking", "Проверяю…")
    status := 0
    delay := 300000
    try {
        headers := Map("Cache-Control", "no-cache")
        if G_UpdatePoll.etag != ""
            headers["If-None-Match"] := G_UpdatePoll.etag
        url := "https://api.github.com/repos/" G_UpdateRepo "/releases?per_page=20"
        req := GitHubRequest(url, "application/vnd.github+json", 16000, headers)
        status := req.Status
        epoch := DateDiff(A_NowUTC, "19700101000000", "Seconds")
        serverDelay := UpdateServerDelay(UpdateHeader(req, "Retry-After"), UpdateHeader(req, "X-RateLimit-Remaining"),
            UpdateHeader(req, "X-RateLimit-Reset"), UpdateHeader(req, "X-Poll-Interval"), epoch)
        if serverDelay > 0
            G_UpdatePoll.notBefore := UpdateClock() + serverDelay
        if status = 304 && G_UpdatePoll.cached {
            UseUpdateCandidate(G_UpdatePoll.cached)
            G_UpdatePoll.failures := 0
            return
        }
        if status != 200
            throw Error("GitHub вернул ошибку HTTP " status)
        result := UpdateCandidate(JSON.parse(req.ResponseText), G_UpdateRepo, G_AppVersion)
        if result.state = "waiting" {
            ; GitHub may expose the release before the EXE or its digest is available.
            G_UpdatePoll.etag := ""
            G_UpdatePoll.cached := 0
            delay := Max(30000, UpdateRetryDelay(++G_UpdatePoll.failures))
            if silent && G_UpdateUrl = ""
                SetUpdateStatus("idle", result.message)
            else
                UpdateCheckFailed(silent, result.message)
            return
        }
        G_UpdatePoll.etag := UpdateHeader(req, "ETag")
        G_UpdatePoll.cached := result
        G_UpdatePoll.failures := 0
        UseUpdateCandidate(result)
    } catch {
        delay := UpdateRetryDelay(++G_UpdatePoll.failures, status)
        if status = 403 || status = 429 {
            G_UpdatePoll.notBefore := Max(G_UpdatePoll.notBefore, UpdateClock() + delay)
            message := "GitHub ограничил частоту проверок. Повторите позже."
        } else if status = 404 {
            message := "GitHub не нашёл опубликованные релизы в репозитории."
        } else {
            message := status ? "GitHub не вернул данные обновления. Попробуйте позже." : "Нет связи с GitHub."
        }
        UpdateCheckFailed(silent, message)
    } finally {
        ScheduleUpdateCheck(Round(delay))
    }
}
InstallUpdate() {
    if G_UpdateState != "available" || G_UpdateUrl = "" || G_UpdateSha = ""
        return
    exe := A_ScriptFullPath
    temp := exe ".download"
    backup := exe ".old"
    SetUpdateStatus("downloading", "Скачиваю версию " G_UpdateLatest "…")
    try {
        req := GitHubRequest(G_UpdateUrl, "application/octet-stream", 90000)
        if req.Status != 200
            throw Error("GitHub download failed")
        stream := ComObject("ADODB.Stream")
        stream.Type := 1 ; adTypeBinary
        stream.Open()
        try {
            stream.Write(req.ResponseBody)
            if stream.Size != G_UpdateSize
                throw Error("Unexpected download size")
            stream.SaveToFile(temp, 2)
        } finally stream.Close()
    } catch {
        try FileDelete(temp)
        SetUpdateStatus("available", "Не удалось скачать обновление. Проверьте сеть и права на запись в папку EXE")
        return
    }
    if !ValidateUpdateFile(temp, G_UpdateSize, G_UpdateSha) {
        try FileDelete(temp)
        SetUpdateStatus("available", "Скачанный файл не прошёл проверку. Попробуйте скачать обновление снова")
        return
    }
    SetUpdateStatus("restarting", "Перезапускаю…")
    SaveState()
    if !ReplaceAndLaunchUpdate(exe, temp, backup, Run) {
        try FileDelete(temp)
        if FileExist(backup)
            SetUpdateStatus("error", "Не удалось выполнить замену. Копия предыдущей версии: " backup)
        else
            SetUpdateStatus("available", "Не удалось заменить или запустить EXE. Текущая версия доступна")
        return
    }
    ExitApp()
}
ValidateUpdateFile(path, size, sha) {
    try return FileGetSize(path) = size && NumGet(FileRead(path, "RAW m2"), "UShort") = 0x5A4D && FileSha256(path) = sha
    return false
}
ReplaceAndLaunchUpdate(exe, temp, backup, launch) {
    movedOriginal := false
    try {
        FileMove(exe, backup) ; Preserve any existing recovery copy.
        movedOriginal := true
        FileMove(temp, exe)
        launch('"' exe '"')
        return true
    } catch {
        if movedOriginal
            try FileMove(backup, exe, true)
        return false
    }
}
FileSha256(path) {
data := FileRead(path, "RAW")
hash := Buffer(32, 0)
hAlg := 0
if DllCall("bcrypt\BCryptOpenAlgorithmProvider", "ptr*", &hAlg, "wstr", "SHA256", "ptr", 0, "uint", 0) != 0
return ""
result := DllCall("bcrypt\BCryptHash", "ptr", hAlg, "ptr", 0, "uint", 0, "ptr", data, "uint", data.Size, "ptr", hash, "uint", 32)
DllCall("bcrypt\BCryptCloseAlgorithmProvider", "ptr", hAlg, "uint", 0)
if result != 0
return ""
hex := ""
loop 32
hex .= Format("{:02x}", NumGet(hash, A_Index - 1, "uchar"))
return hex
}
OverlaySettingsPayload() {
global G_OverlayHotkey, G_OverlaySize, G_OverlayOpacity
return Map(
"hotkey", G_OverlayHotkey,
"size", G_OverlaySize,
"opacity", G_OverlayOpacity)
}
ApplyOverlaySettings(raw) {
global G_OverlaySize, G_OverlayOpacity, G_OverlayHotkey
requestedHotkey := JsonStringField(raw, "hotkey")
hotkeyOk := requestedHotkey = "" ? true : RegisterOverlayHotkey(requestedHotkey)
G_OverlaySize := NormalizeOverlaySize(JsonStringField(raw, "size"))
G_OverlayOpacity := Max(72, Min(100, Round(JsonNumberField(raw, "opacity", G_OverlayOpacity))))
ApplyOverlayWindowSettings(true)
SaveSettings()
PushState(false)
PushOverlayState()
if hotkeyOk
PushSystemResult(true, "Настройки быстрого меню сохранены")
else
PushSystemResult(false, "Не удалось назначить клавишу быстрого меню: она занята или не поддерживается")
}
NormalizePunishmentCommands(value) {
commands := []
for _, rawLine in StrSplit(StrReplace(value, "`r", ""), "`n") {
line := Trim(rawLine)
if line = ""
continue
commands.Push(SubStr(line, 1, 300))
if commands.Length >= 100
break
}
return Join(commands, "`n")
}
PunishmentCommandList() {
global G_PunishmentCommands
commands := []
for _, line in StrSplit(G_PunishmentCommands, "`n") {
line := Trim(line)
if line != ""
commands.Push(line)
}
return commands
}
PunishmentSettingsPayload() {
global G_PunishmentCommands, G_PunishmentCooldown, G_PunishmentRunning, G_PunishmentProgress
return Map(
"commands", G_PunishmentCommands,
"cooldown", G_PunishmentCooldown,
"running", G_PunishmentRunning ? 1 : 0,
"progress", G_PunishmentProgress,
"total", PunishmentCommandList().Length)
}
PushPunishmentResult(ok, message) {
global G_Core
if G_Core
try G_Core.PostWebMessageAsString(JsonDump(Map("type", "punishmentResult", "ok", ok ? 1 : 0, "message", message)))
}
ApplyPunishmentSettings(raw) {
global G_PunishmentCommands, G_PunishmentCooldown
G_PunishmentCommands := NormalizePunishmentCommands(JsonStringField(raw, "commands"))
G_PunishmentCooldown := Max(0.5, Min(300, JsonNumberField(raw, "cooldown", G_PunishmentCooldown)))
SaveSettings()
PushState(false)
}
RunPunishmentBatchFromUi() {
global G_PunishmentRunning
if G_PunishmentRunning {
StopPunishmentBatch()
return
}
if PunishmentCommandList().Length = 0 {
PushPunishmentResult(false, "Добавьте хотя бы одну команду наказания")
return
}
HideBinder()
SetTimer(RunPunishmentBatchAfterUi, -240)
}
RunPunishmentBatchAfterUi() {
RunPunishmentBatch(true)
}
StopPunishmentBatch() {
global G_PunishmentCancel
G_PunishmentCancel := true
}
WaitPunishmentCooldown(seconds) {
global G_PunishmentCancel
deadline := A_TickCount + Round(seconds * 1000)
while A_TickCount < deadline {
if G_PunishmentCancel
return false
Sleep(Min(100, Max(1, deadline - A_TickCount)))
}
return !G_PunishmentCancel
}
RunPunishmentBatch(fromUi := true) {
global G_PunishmentRunning, G_PunishmentCancel, G_PunishmentProgress
global G_PunishmentCooldown, G_Usage, G_History
if G_PunishmentRunning
return
commands := PunishmentCommandList()
if commands.Length = 0
return
G_PunishmentRunning := true
G_PunishmentCancel := false
G_PunishmentProgress := 0
PushState(false)
sent := 0
aborted := false
cancelled := false
try {
game := PrepareGameFocus(fromUi)
if !game {
aborted := true
} else {
for index, command in commands {
if G_PunishmentCancel || !WinActive("ahk_id " game) {
cancelled := true
break
}
TapGameKey("t")
Sleep(index = 1 ? 620 : 430)
if G_PunishmentCancel || !WinActive("ahk_id " game) {
cancelled := true
break
}
SendText(command)
Sleep(120)
if G_PunishmentCancel || !WinActive("ahk_id " game) {
cancelled := true
break
}
TapGameKey("Enter")
sent += 1
G_PunishmentProgress := sent
G_Usage["punishment:batch"] := (G_Usage.Has("punishment:batch") ? G_Usage["punishment:batch"] : 0) + 1
PushState(false)
if index < commands.Length && !WaitPunishmentCooldown(G_PunishmentCooldown) {
cancelled := true
break
}
}
}
} finally {
G_PunishmentRunning := false
G_PunishmentProgress := 0
}
if sent > 0 {
row := EnsureToday()
row["commands"] += sent
row["activations"] += sent
G_History.InsertAt(1, Map(
"trigger", "Массовая выдача · " sent,
"category", "Наказания",
"time", FormatTime(, "HH:mm"),
"report", 0))
while G_History.Length > 12
G_History.Pop()
ScheduleSave()
}
if aborted
PushPunishmentResult(false, "Команды не отправлены: не удалось переключиться в игру")
else if cancelled
PushPunishmentResult(false, "Выдача остановлена. Отправлено: " sent " из " commands.Length)
else
PushPunishmentResult(true, "Готово. Отправлено наказаний: " sent)
PushState(false)
}
TapGameKey(key, hold := 45) {
Send("{" key " down}")
Sleep(hold)
Send("{" key " up}")
}
PrepareGameFocus(fromUi) {
global G_Gui
if fromUi && G_Gui {
deadline := A_TickCount + 1500
while A_TickCount < deadline && WinActive("ahk_id " G_Gui.Hwnd)
Sleep(40)
}
game := 0
try game := WinExist("ahk_class grcWindow")
if game {
if !WinActive("ahk_id " game) {
try WinActivate("ahk_id " game)
try WinWaitActive("ahk_id " game, , 1.2)
}
if WinActive("ahk_id " game)
Sleep(180)
}
return game && WinActive("ahk_id " game) ? game : 0
}
TriggerFired(item, *) {
    ; Send each expansion as one AHK thread so that hotstrings cannot interleave keystrokes.
    Critical("On")
    replacement := StrReplace(item["text"], "%dis%", G_Discord)
    replacement := StrReplace(replacement, "%gadis%", G_GaDiscord)
    replacement := StrReplace(replacement, "%zgadis%", G_ZgaDiscord)
    isReport := InStr(replacement, "{rep}", false) > 0
    if SendReplacement(replacement)
        RecordActivation(item, isReport)
}
SendReplacement(text) {
    ; Hotstrings send text without taking ownership of the user's clipboard.
    target := WinExist("A")
    if !target
        return false
    text := RegExReplace(text, "i)\{rep\}")
    text := RegExReplace(text, "i)\{space\}", " ")
    text := StrReplace(text, "{!}", "!")
    pattern := "i)\{(enter|left\s+(\d+))\}|(`r`n|[`r`n`t])"
    pos := 1
    while RegExMatch(text, pattern, &marker, pos) {
        if marker.Pos > pos && !SendLiteralText(SubStr(text, pos, marker.Pos - pos), target)
            return false
        if !WinActive("ahk_id " target)
            return false
        if marker[1] = "enter"
            Send("{Enter}")
        else if marker[2] != "" {
            if marker[2] + 0 > 0
                Send("{Left " (marker[2] + 0) "}")
        }
        else if marker[3] != ""
            ; Send a text character, leaving the action of pressing Enter to {enter}.
            SendInput(marker[3] = "`t" ? "{U+0009}" : "{U+000A}")
        pos := marker.Pos + marker.Len
    }
    return pos > StrLen(text) || SendLiteralText(SubStr(text, pos), target)
}
SendLiteralText(text, target) {
    global G_PasteTriggers
    if G_PasteTriggers
        return PasteTriggerText(text, target)
    total := StrLen(text)
    ; Large custom templates can outrun the client even when SendInput accepts a batch.
    chunkSize := total > 2000 ? 160 : 500
    pause := total > 2000 ? 35 : 15
    pos := 1
    while pos <= total {
        if !WinActive("ahk_id " target)
            return false
        length := Min(chunkSize, total - pos + 1)
        if pos + length <= total {
            ; Keep UTF-16 surrogate pairs together at the batch boundary.
            lastUnit := NumGet(StrPtr(text) + (pos + length - 2) * 2, "UShort")
            if lastUnit >= 0xD800 && lastUnit <= 0xDBFF
                length -= 1
        }
        SendText(SubStr(text, pos, length))
        pos += length
        if pos <= total
            Sleep(pause)
    }
    return true
}
PasteTriggerText(text, target) {
    previousCritical := A_IsCritical
    Critical("On")
    owned := false
    try {
        if !WinActive("ahk_id " target) || DllCall("GetOpenClipboardWindow", "ptr")
            return false
        sequence := DllCall("GetClipboardSequenceNumber", "uint")
        original := ClipboardAll()
        if DllCall("GetClipboardSequenceNumber", "uint") != sequence || !WinActive("ahk_id " target)
            return false
        A_Clipboard := text
        sequence := DllCall("GetClipboardSequenceNumber", "uint")
        owned := true
        if !WinActive("ahk_id " target)
            return false
        SendInput("^v")
        Sleep(220)
        return WinActive("ahk_id " target) != 0
    } catch {
        return false
    } finally {
        if owned {
            Loop 8 {
                if DllCall("GetClipboardSequenceNumber", "uint") != sequence
                    break
                try {
                    if !DllCall("GetOpenClipboardWindow", "ptr") {
                        A_Clipboard := original
                        break
                    }
                }
                Sleep(25)
            }
        }
        Critical(previousCritical)
    }
}
CopyToClipboard(sender, id, text) {
    if !RegExMatch(id, "^\d{1,12}$")
        return
    SetTimer(CompleteClipboardCopy.Bind(sender, id, text, 0), -1)
}
CompleteClipboardCopy(sender, id, text, attempt) {
    Critical("On")
    ok := false
    if text != "" && StrLen(text) <= 30000 {
        try {
            if DllCall("GetOpenClipboardWindow", "ptr")
                throw Error("Clipboard is busy")
            A_Clipboard := text
            ok := true
        } catch {
            if attempt < 8 {
                SetTimer(CompleteClipboardCopy.Bind(sender, id, text, attempt + 1), -100)
                return
            }
        }
    }
    try sender.PostWebMessageAsString(JsonDump(Map("type", "clipboardResult", "id", id, "ok", ok ? 1 : 0)))
}
MetricForCategory(category) {
if category = "Телепорты"
return "teleports"
if category = "Команды" || category = "Наказания"
return "commands"
if category = "Адм Ответы" || category = "Приветствие" || category = "Discord"
return "replies"
return ""
}
RecordActivation(item, isReport) {
global G_Usage, G_History
row := EnsureToday()
row["activations"] += 1
metric := MetricForCategory(item["category"])
if metric != ""
row[metric] += 1
if isReport
row["reports"] += 1
trigger := item["trigger"]
G_Usage[trigger] := (G_Usage.Has(trigger) ? G_Usage[trigger] : 0) + 1
G_History.InsertAt(1, Map(
"trigger", trigger,
"category", item["category"],
"time", FormatTime(, "HH:mm"),
"report", isReport ? 1 : 0))
while G_History.Length > 12
G_History.Pop()
ScheduleSave()
PushLiveSoon()
}
PushLiveSoon() {
SetTimer(PushLiveState, -120)
}
PushLiveState() {
global G_Core
if G_Core
G_Core.PostWebMessageAsString(BuildStateJson(false))
}
PushState(includeTriggers := true) {
global G_Core
if G_Core
G_Core.PostWebMessageAsString(BuildStateJson(includeTriggers))
}
BuildStateJson(includeTriggers := true) {
global G_PasteTriggers
global G_Enabled, G_DailyGoals, G_Discord, G_GaDiscord, G_ZgaDiscord, G_Triggers, G_StartedAt
global G_CustomTriggers, G_DeletedTriggers, G_Gender
payload := Map(
"type", includeTriggers ? "state" : "stats",
"enabled", G_Enabled ? 1 : 0,
"pasteTriggers", G_PasteTriggers ? 1 : 0,
"goal", GoalForToday(),
"goals", G_DailyGoals,
"settings", Map("discord", G_Discord, "gadis", G_GaDiscord, "zgadis", G_ZgaDiscord, "gender", G_Gender),
"overlay", OverlaySettingsPayload(),
"punishments", PunishmentSettingsPayload(),
"tune", TuneSettingsPayload(),
"update", UpdateSettingsPayload(),
"today", EnsureToday(),
"totals", Totals(),
"daily", DailySeries(30),
"week", WeekSeries(),
"popular", PopularTriggers(8),
"recent", G_History,
"uptimeMinutes", Floor((A_TickCount - G_StartedAt) / 60000))
if includeTriggers {
payload["triggers"] := TriggerPayload()
payload["triggerCount"] := G_Triggers.Length
payload["triggerChanges"] := Map("custom", G_CustomTriggers.Count, "deleted", G_DeletedTriggers.Count)
}
return JsonDump(payload)
}
Totals() {
global G_Daily
total := EmptyStatRow()
for _, row in G_Daily
for key, value in row
total[key] += value
return total
}
DailySeries(days) {
global G_Daily
out := []
Loop days {
stamp := DateAdd(A_Now, -(days - A_Index), "Days")
key := FormatTime(stamp, "yyyy-MM-dd")
row := G_Daily.Has(key) ? G_Daily[key] : EmptyStatRow()
out.Push(Map(
"date", key,
"label", FormatTime(stamp, "dd.MM"),
"reports", row["reports"],
"replies", row["replies"],
"commands", row["commands"],
"teleports", row["teleports"],
"activations", row["activations"]))
}
return out
}
WeekSeries() {
global G_Daily
out := []
monday := DateAdd(A_Now, -Mod(A_WDay + 5, 7), "Days")
Loop 7 {
stamp := DateAdd(monday, A_Index - 1, "Days")
key := FormatTime(stamp, "yyyy-MM-dd")
row := G_Daily.Has(key) ? G_Daily[key] : EmptyStatRow()
out.Push(Map("date", key, "reports", row["reports"]))
}
return out
}
PopularTriggers(limit) {
global G_Usage, G_Triggers
copy := Map()
for trigger, count in G_Usage
copy[trigger] := count
out := []
Loop limit {
bestTrigger := ""
bestCount := -1
for trigger, count in copy {
if count > bestCount {
bestTrigger := trigger
bestCount := count
}
}
if bestTrigger = ""
break
category := "Прочее"
for _, item in G_Triggers {
if item["trigger"] = bestTrigger {
category := item["category"]
break
}
}
out.Push(Map("trigger", bestTrigger, "count", bestCount, "category", category))
copy.Delete(bestTrigger)
}
return out
}
TriggerPayload() {
global G_Triggers, G_Usage, G_CustomTriggers
out := []
for _, item in G_Triggers {
out.Push(Map(
"trigger", item["trigger"],
"text", item["text"],
"category", item["category"],
"custom", G_CustomTriggers.Has(item["trigger"]) ? 1 : 0,
"uses", G_Usage.Has(item["trigger"]) ? G_Usage[item["trigger"]] : 0))
}
return out
}
OnWebMessage(sender, args) {
    if !BinderPage(args.Source, "index")
        return
    try raw := args.TryGetWebMessageAsString()
    catch
        return
    cmd := WebCommand(raw)
    if cmd = "copyText"
        CopyToClipboard(sender, JsonStringField(raw, "id"), JsonStringField(raw, "text"))
    else if cmd != ""
        RouteMessage(raw, cmd)
}
WebCommand(raw) {
    try {
        payload := JSON.parse(raw)
        if payload is Map && payload.Get("cmd", "") is String
            return payload.Get("cmd", "")
    }
    return ""
}
RouteMessage(raw, cmd) {
global G_PasteTriggers, G_SettingsFile
global G_TunePanelShown
global G_Gui, G_Enabled, G_DailyGoal, G_DailyGoals, G_Discord, G_GaDiscord, G_ZgaDiscord, G_TriggerFile
if cmd = "ready" {
PushState(true)
} else if cmd = "window" {
action := JsonStringField(raw, "action")
switch action {
case "drag": DragBinder()
case "min": G_Gui.Minimize()
case "close": HideBinder()
}
} else if cmd = "toggleEnabled" {
ToggleEnabled()
} else if cmd = "setTriggerPasteMode" {
    enabled := JsonNumberField(raw, "enabled", 0) = 1
    try {
        IniWrite(enabled ? "1" : "0", G_SettingsFile, "binder", "pasteTriggers")
        G_PasteTriggers := enabled
    } catch {
        PushSystemResult(false, "Не удалось сохранить способ подстановки")
    }
    PushState(false)
} else if cmd = "setGender" {
SetTriggerGender(JsonStringField(raw, "gender"))
} else if cmd = "setSettings" {
goalsSpec := JsonStringField(raw, "goals")
if goalsSpec != "" {
ApplyDailyGoals(goalsSpec)
} else if RegExMatch(raw, '"goal"\s*:\s*(\d+)', &mg) {
G_DailyGoal := Max(1, Min(9999, mg[1] + 0))
for _, day in ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
G_DailyGoals[day] := G_DailyGoal
}
G_Discord := JsonStringField(raw, "discord")
G_GaDiscord := JsonStringField(raw, "gadis")
G_ZgaDiscord := JsonStringField(raw, "zgadis")
SaveSettings()
PushState(false)
} else if cmd = "setWeekReports" {
ApplyWeekReports(JsonStringField(raw, "days"))
} else if cmd = "setOverlaySettings" {
ApplyOverlaySettings(raw)
} else if cmd = "previewOverlay" {
ShowOverlay()
} else if cmd = "tunePanelHidden" {
G_TunePanelShown := false
} else if cmd = "checkUpdate" {
SetTimer(() => CheckForUpdate(false), -10)
} else if cmd = "installUpdate" {
SetTimer(InstallUpdate, -10)
} else if cmd = "setUpdateSettings" {
ApplyUpdateSettings(raw)
} else if cmd = "setTuneSettings" {
ApplyTuneSettings(raw)
} else if cmd = "setPunishmentSettings" {
ApplyPunishmentSettings(raw)
} else if cmd = "runPunishments" {
RunPunishmentBatchFromUi()
} else if cmd = "stopPunishments" {
StopPunishmentBatch()
} else if cmd = "restartBinder" {
SetTimer(RestartBinder, -160)
} else if cmd = "saveTrigger" {
SaveTriggerFromMessage(raw)
} else if cmd = "deleteTrigger" {
DeleteTriggerFromMessage(raw)
} else if cmd = "resetTriggerChanges" {
ResetTriggerChanges()
} else if cmd = "refreshData" {
StartRefresh(JsonStringField(raw, "target"))
} else if cmd = "openUrl" {
OpenExternalUrl(JsonStringField(raw, "url"))
} else if cmd = "reloadTriggers" {
LoadTriggers()
RegisterAllHotstrings()
PushState(true)
PushOverlayState()
} else if cmd = "openTriggerFile" {
Run('explorer.exe /select,"' G_TriggerFile '"')
}
}
OnOverlayMessage(sender, args) {
if !BinderPage(args.Source, "overlay")
return
try raw := args.TryGetWebMessageAsString()
catch
return
cmd := WebCommand(raw)
if cmd = "ready" {
PushOverlayState()
} else if cmd = "window" {
action := JsonStringField(raw, "action")
if action = "drag"
DragOverlay()
else if action = "close"
HideOverlay()
} else if cmd = "copyText" {
CopyToClipboard(sender, JsonStringField(raw, "id"), JsonStringField(raw, "text"))
} else if cmd = "openSection" {
view := JsonStringField(raw, "view")
allowed := Map("home", 1, "triggers", 1, "items", 1, "weapons", 1, "rules", 1, "info", 1, "settings", 1)
if allowed.Has(view)
OpenBinderSection(view, JsonStringField(raw, "query"))
} else if cmd = "toggleEnabled" {
ToggleEnabled()
} else if cmd = "openPunishments" {
OpenBinderSection("home", "__punishments__")
} else if cmd = "restartBinder" {
HideOverlay()
SetTimer(RestartBinder, -160)
}
}
PushOverlayState() {
global G_OverlayCore, G_Enabled, G_Gender, G_Triggers
if !G_OverlayCore
return
payload := Map(
"type", "overlayState",
"enabled", G_Enabled ? 1 : 0,
"gender", G_Gender,
"triggerCount", G_Triggers.Length,
"overlay", OverlaySettingsPayload(),
"triggers", TriggerPayload())
try G_OverlayCore.PostWebMessageAsString(JsonDump(payload))
}
OpenExternalUrl(url) {
if RegExMatch(url, 'i)^https://[a-z0-9.-]+(?::\d+)?/[^\s"<>]*$')
    try Run(url)
}
ApplyWeekReports(spec) {
global G_Daily
if spec = ""
return
changed := 0
for _, part in StrSplit(spec, ";") {
pair := StrSplit(Trim(part), "=")
if pair.Length < 2
continue
day := Trim(pair[1])
if !RegExMatch(day, "^\d{4}-\d{2}-\d{2}$") || !IsNumber(pair[2])
continue
value := Max(0, Min(99999, Round(pair[2] + 0)))
if !G_Daily.Has(day)
G_Daily[day] := EmptyStatRow()
G_Daily[day]["reports"] := value
if G_Daily[day]["activations"] < value
G_Daily[day]["activations"] := value
changed += 1
}
if !changed
return
EnsureToday()
ScheduleSave()
PushState(false)
}
ScrapeUrl(mode) {
if mode = "rules"
return "https://forum.majestic-rp.ru/forums/general-server-rules/"
if mode = "weapons"
return "https://fletcher-wiki.com/majestic/weapons"
return "https://fletcher-wiki.com/majestic/items"
}
ScrapeFile(mode) {
global G_Root
return G_Root "\data\" (mode = "rules" ? "rules.json" : mode = "weapons" ? "weapons.json" : "items.json")
}
StartupWeaponsFetch() {
global G_Root
if !FileExist(G_Root "\data\weapons.json")
SetTimer(() => StartRefresh("weapons"), -12000)
}
StartRefresh(target) {
global G_ScrapeQueue, G_ScrapeMode
if G_ScrapeMode != "" {
PushRefresh("error", (target = "rules" || target = "weapons") ? target : "items", 0, 0, "", "Обновление уже идёт")
return
}
G_ScrapeQueue := []
if (target = "all" || target = "items" || target = "")
G_ScrapeQueue.Push("items")
if (target = "all" || target = "weapons")
G_ScrapeQueue.Push("weapons")
if (target = "all" || target = "rules")
G_ScrapeQueue.Push("rules")
RunNextScrape()
}
RunNextScrape() {
global G_ScrapeQueue, G_ScrapeMode, G_ScrapeBuffer, G_ScrapeSeen, G_ScrapeClosed, G_Env, G_ScrapeGui
if G_ScrapeQueue.Length = 0 {
G_ScrapeMode := ""
return
}
G_ScrapeMode := G_ScrapeQueue.RemoveAt(1)
G_ScrapeBuffer := ""
G_ScrapeSeen := 0
G_ScrapeClosed := false
PushRefresh("start", G_ScrapeMode, 0, 0, "", "")
try {
G_ScrapeGui := Gui("-Caption +ToolWindow +Disabled +Owner" G_Gui.Hwnd, "")
G_ScrapeGui.BackColor := "0E0E0E"
G_ScrapeGui.Show("x-4200 y-4200 w1180 h900 NoActivate")
WebView2.Create(G_ScrapeGui.Hwnd, ScrapeControllerReady, G_Env)
SetTimer(ScrapeTimeout, -300000)
} catch as err {
FinishScrape(false, "Не удалось открыть фоновое окно")
}
}
ScrapeControllerReady(controller) {
global G_ScrapeCtrl, G_ScrapeCore, G_ScrapeMode, G_UiDir
if G_ScrapeMode = "" {
try controller.Close()
return
}
try {
G_ScrapeCtrl := controller
controller.Fill()
core := controller.CoreWebView2
G_ScrapeCore := core
try core.Settings.AreDefaultContextMenusEnabled := false
try core.Settings.AreDevToolsEnabled := false
try core.Settings.AreBrowserAcceleratorKeysEnabled := false
core.add_WebMessageReceived(OnScrapeMessage)
url := ScrapeUrl(G_ScrapeMode)
script := "window.__RB_MODE=" Chr(39) G_ScrapeMode Chr(39) ";`n" FileRead(G_UiDir "\scraper.js", "UTF-8")
core.AddScriptToExecuteOnDocumentCreatedAsync(script).then((*) => core.Navigate(url))
} catch as err {
FinishScrape(false, "Не удалось запустить сборщик данных")
}
}
OnScrapeMessage(sender, args) {
    if !G_ScrapeCore || sender.Ptr != G_ScrapeCore.Ptr || G_ScrapeClosed
        return
    host := G_ScrapeMode = "rules" ? "forum\.majestic-rp\.ru" : "(?:www\.)?fletcher-wiki\.com"
    if RegExMatch(args.Source, "^https://" host "/")
        try HandleScrapeMessage(args.TryGetWebMessageAsString())
}
HandleScrapeMessage(raw) {
    global G_ScrapeBuffer, G_ScrapeSeen
    static expected := 0
    message := JSON.parse(raw)
    if !(message is Map)
        return
    switch message.Get("rb", "") {
    case "progress":
        PushRefresh("progress", G_ScrapeMode, message.Get("done", 0), message.Get("total", 0), message.Get("label", ""), "")
    case "error":
        FinishScrape(false, message.Get("message", ""))
    case "chunk":
        if message.Get("mode", "") != G_ScrapeMode
            return
        index := message.Get("index", -1)
        parts := message.Get("parts", 0)
        body := message.Get("body", "")
        if !G_ScrapeSeen
            expected := parts
        if !(parts is Integer) || parts < 1 || parts > 500 || parts != expected || index != G_ScrapeSeen || !(body is String) || StrLen(body) > 96000 {
            FinishScrape(false, "Справочник получен не полностью. Попробуйте обновить его снова")
            return
        }
        G_ScrapeBuffer .= body
        if ++G_ScrapeSeen = parts
            FinishScrape(true, "")
    }
}
FinishScrape(ok, message) {
global G_ScrapeMode, G_ScrapeBuffer, G_ScrapeClosed
if G_ScrapeClosed || G_ScrapeMode = ""
return
G_ScrapeClosed := true
SetTimer(ScrapeTimeout, 0)
mode := G_ScrapeMode
if (ok && StrLen(G_ScrapeBuffer) > 200) {
file := ScrapeFile(mode)
saved := false
try {
data := JSON.parse(G_ScrapeBuffer)
records := data is Map ? data.Get(mode = "rules" ? "docs" : mode, "") : ""
if records is Array && records.Length
saved := WriteTextFile(file, G_ScrapeBuffer, "UTF-8-RAW")
}
if saved
PushRefresh("done", mode, 0, 0, "", "")
else
PushRefresh("error", mode, 0, 0, "", "Не удалось сохранить файл справочника")
} else {
PushRefresh("error", mode, 0, 0, "", message != "" ? message : "Источник недоступен, попробуйте позже")
}
SetTimer(CloseScrapeAndContinue, -120)
}
CloseScrapeAndContinue() {
global G_ScrapeMode, G_ScrapeBuffer
CloseScrapeView()
G_ScrapeMode := ""
G_ScrapeBuffer := ""
RunNextScrape()
}
CloseScrapeView() {
global G_ScrapeCtrl, G_ScrapeCore, G_ScrapeGui
try G_ScrapeCtrl.Close()
G_ScrapeCore := 0
G_ScrapeCtrl := 0
if G_ScrapeGui {
try G_ScrapeGui.Destroy()
G_ScrapeGui := 0
}
}
ScrapeTimeout() {
FinishScrape(false, "Превышено время ожидания источника")
}
PushRefresh(stateName, target, done, total, label, message) {
global G_Core
if !G_Core
return
payload := Map(
"type", "refresh",
"state", stateName,
"target", target,
"done", done,
"total", total,
"label", label,
"message", message)
try G_Core.PostWebMessageAsString(JsonDump(payload))
}
JsonStringField(raw, field) {
pattern := '"' field '"\s*:\s*"((?:[^"\\]|\\.)*)"'
if RegExMatch(raw, pattern, &m)
return JsonUnescape(m[1])
return ""
}
JsonNumberField(raw, field, fallback := 0) {
pattern := '"' field '"\s*:\s*(?:"(-?\d+(?:\.\d+)?)"|(-?\d+(?:\.\d+)?))'
if RegExMatch(raw, pattern, &m)
return (m[1] != "" ? m[1] : m[2]) + 0
return fallback
}
JsonUnescape(value) {
value := StrReplace(value, "\\", Chr(1))
value := StrReplace(value, '\"', '"')
value := StrReplace(value, "\/", "/")
value := StrReplace(value, "\n", "`n")
value := StrReplace(value, "\r", "`r")
value := StrReplace(value, "\t", "`t")
value := StrReplace(value, "\b", Chr(8))
value := StrReplace(value, "\f", Chr(12))
pos := 1
while RegExMatch(value, "\\u([0-9a-fA-F]{4})", &m, pos) {
ch := Chr("0x" m[1])
value := SubStr(value, 1, m.Pos - 1) ch SubStr(value, m.Pos + m.Len)
pos := m.Pos + StrLen(ch)
}
return StrReplace(value, Chr(1), "\")
}
JsonEscape(value) {
value := value ""
value := StrReplace(value, "\", "\\")
value := StrReplace(value, '"', '\"')
value := StrReplace(value, "`r", "\r")
value := StrReplace(value, "`n", "\n")
value := StrReplace(value, "`t", "\t")
pos := 1
while RegExMatch(value, '[\x01-\x1f]', &control, pos) {
    escaped := Format("\u{:04X}", Ord(control[0]))
    value := SubStr(value, 1, control.Pos - 1) escaped SubStr(value, control.Pos + 1)
    pos := control.Pos + StrLen(escaped)
}
return value
}
JsonDump(value) {
if IsObject(value) {
if value is Array {
parts := []
for _, item in value
parts.Push(JsonDump(item))
return "[" Join(parts, ",") "]"
}
parts := []
for key, item in value
parts.Push('"' JsonEscape(key) '":' JsonDump(item))
return "{" Join(parts, ",") "}"
}
if Type(value) = "Integer" || Type(value) = "Float"
return value
return '"' JsonEscape(value) '"'
}
Join(items, separator := "") {
out := ""
for index, value in items
out .= (index > 1 ? separator : "") value
return out
}
