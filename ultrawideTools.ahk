#Requires AutoHotkey v2.0   ; needs AutoHotkey v2 (gives a clear message instead of odd errors on v1)
#SingleInstance Force       ; starting the script again replaces the running copy, without asking
DetectHiddenWindows true    ; also find hidden windows (needed to bring a hidden taskbar back)
SetWinDelay 10              ; pause after each window command, in ms (AutoHotkey's default, 100, feels sluggish)

; ============================================================
; ULTRAWIDE TOOLS - window slots, taskbar toggle, side dimmers
;
;   Snap the active window to the LEFT / CENTER / RIGHT slot (press again to put it back
;   where it was), hide the taskbar completely (no hover pop-up), darken the side slots.
;   Keys and options are set just below.
; ============================================================

; ------------------------------------------------------------
; HOTKEYS - change the keys here
;   ! = Alt   + = Shift   ^ = Ctrl   # = Win        e.g. "#!vk25" = Win+Alt+Left
;   Arrow keys are written as key codes: vk25 = Left, vk26 = Up, vk27 = Right, vk28 = Down.
;   That's on purpose: written as "Left" etc. they still work, but through AutoHotkey's
;   keyboard hook, which Windows can silently drop after lock/unlock, sleep or heavy load.
;   Letters and F-keys can be written normally ("^!s", "^!F9"). Use "" to turn a key off.
;   Pick combos Windows doesn't use itself (not Win+Left, Win+A...), or they fall back to the hook.
; ------------------------------------------------------------
KEY_SNAP_LEFT     := "!vk25"     ; Alt+Left         snap to the left slot
KEY_SNAP_CENTER   := "!vk26"     ; Alt+Up           snap to the center slot
KEY_SNAP_RIGHT    := "!vk27"     ; Alt+Right        snap to the right slot
KEY_CENTER_AS_IS  := "!+vk26"    ; Alt+Shift+Up     center without resizing (for games where the mouse is off)
KEY_TASKBAR       := "!vk28"     ; Alt+Down         hide / show the taskbar
KEY_DIM_LEFT      := "!+vk25"    ; Alt+Shift+Left   cycle the left dimmer
KEY_DIM_RIGHT     := "!+vk27"    ; Alt+Shift+Right  cycle the right dimmer
KEY_RESET         := "!+vk28"    ; Alt+Shift+Down   reset everything (windows, taskbar, dimmers)

; ------------------------------------------------------------
; SETTINGS
; ------------------------------------------------------------
; How wide the center slot is (the side slots split the rest).
; "auto": on ultrawide monitors, the center is a 16:9 screen at the monitor's full height,
;   e.g. 2560x1440 on 5120x1440 and 3440x1440, 3840x2160 on 7680x2160, 1920x1080 on
;   3840x1080 and 2560x1080. On 16:9 and other regular monitors: three equal slots.
; To choose yourself, put a ; in front of the "auto" line and remove the ; from one of the
; lines below it (a share of the screen width).
CENTER_RATIO := "auto"
; CENTER_RATIO := 0.50   ; half the width
; CENTER_RATIO := 0.40   ; a narrower center, for wider side slots on 21:9 monitors
; CENTER_RATIO := 0.334  ; three equal slots

BORDERLESS      := true                 ; snapped windows lose their Windows title bar and borders
DARKNESS_LEVELS := [128, 179, 217, 255] ; dimmer opacity steps (255 = black)
RUN_AS_ADMIN    := false                ; true = can also move windows of apps running as admin

; Apps that draw their own title bar (Chrome, Discord, VS Code, Notepad, Explorer, Terminal,
; IntelliJ, Word...) are found automatically: their content starts at the very top of the
; window. They keep their frame, are fitted by their content and clipped to their slot.
; Window classes listed here are always treated that way, even if detection can't tell
; (e.g. a window whose frame was already stripped by something else).
SELF_DRAWN_CLASSES := Map("Chrome_WidgetWin_1", true)

; Some tabbed apps leave an empty strip above their tabs unless they're maximized (it's for
; dragging the window). These are snapped while staying maximized, so they keep their
; maximized layout: tabs at the very top, window buttons in line with them.
MAXIMIZED_LAYOUT := Map(
    "CASCADIA_HOSTING_WINDOW_CLASS", true,  ; Windows Terminal
    "CabinetWClass", true,                  ; File Explorer
    "Notepad", true)                        ; Notepad

; ------------------------------------------------------------
; CONSTANTS
; ------------------------------------------------------------
WS_CAPTION    := 0x00C00000
WS_THICKFRAME := 0x00040000
FRAME_BITS    := WS_CAPTION | WS_THICKFRAME
FULL_FRAME    := FRAME_BITS | 0x00080000 | 0x00020000 | 0x00010000   ; + system menu, minimize, maximize
WS_POPUP      := 0x80000000
WS_CHILD      := 0x40000000

SWP_NOSIZE := 0x1, SWP_NOMOVE := 0x2, SWP_NOZORDER := 0x4, SWP_NOACTIVATE := 0x10
SWP_FRAMECHANGED := 0x20, SWP_NOOWNERZORDER := 0x200, SWP_NOSENDCHANGING := 0x400

; ------------------------------------------------------------
; STATE
; ------------------------------------------------------------
global Managed := Map()                 ; hwnd -> {slot, style, placement, placedRect, selfDrawn, keepsFrame, frameReturns, asIs, bars, maxLayout, corner, clipped, pid}
global Slots := Map("left", 0, "center", 0, "right", 0)
global TaskbarHidden := false
global SavedWorkAreas := []             ; work areas from before the taskbar was hidden
global Dimmers := Map("left", {gui: 0, level: 0}, "right", {gui: 0, level: 0})
global ClipHooks := Map()               ; pid -> move/resize listener for clipped windows

if RUN_AS_ADMIN && !A_IsAdmin {
    try Run('*RunAs "' A_AhkPath '" /restart "' A_ScriptFullPath '"')
    ExitApp
}

A_IconTip := "ultrawideTools"
SetDpiAware()
OnExit(Cleanup)

; ------------------------------------------------------------
; HOTKEY SETUP
; The keys from the top, registered directly with Windows, which (unlike a keyboard hook)
; can't be silently dropped on lock/unlock, sleep, driver installs or heavy load.
; ------------------------------------------------------------
HOTKEYS := Map()
for hk, fn in Map(
        KEY_SNAP_LEFT,   SnapToggle.Bind("left"),
        KEY_SNAP_CENTER, SnapToggle.Bind("center"),
        KEY_SNAP_RIGHT,  SnapToggle.Bind("right"),
        KEY_CENTER_AS_IS, SnapToggle.Bind("center", true),
        KEY_TASKBAR,     ToggleTaskbar,
        KEY_DIM_LEFT,    CycleDimmer.Bind("left"),
        KEY_DIM_RIGHT,   CycleDimmer.Bind("right"),
        KEY_RESET,       ResetAll)
    if hk != "" {
        Hotkey(hk, Action.Bind(fn, RegExReplace(hk, "^[~*$<>!+^#]+")))   ; the key without its modifiers
        HOTKEYS[hk] := true
    }

; Every hotkey runs through here:
;  - Critical: another hotkey can't interrupt halfway and corrupt state;
;    presses made meanwhile are queued instead of lost.
;  - KeyWait: holding the key doesn't auto-repeat the toggle (hide/show/hide...).
;    Capped at 2 s, so a key-release Windows never delivers (e.g. you locked the PC
;    mid-press) can't leave that hotkey stuck waiting forever.
Action(fn, key, *) {
    Critical "On"
    ; Stop the app from opening its menu bar when Alt is released.
    if GetKeyState("Alt")
        Send "{Blind}{vkE8}"
    SetDpiAware()
    try fn()
    catch as e
        Notify("ultrawideTools: " e.Message)
    Critical "Off"
    KeyWait key, "T2"
}

; ------------------------------------------------------------
; SELF-HEALING
; Re-checks itself after anything that can knock it out of shape.
; ------------------------------------------------------------
DllCall("wtsapi32\WTSRegisterSessionNotification", "Ptr", A_ScriptHwnd, "UInt", 0)
OnMessage(0x02B1, OnSessionChange)      ; lock / unlock / reconnect
OnMessage(0x0218, OnPowerChange)        ; sleep / resume
OnMessage(0x007E, OnDisplayChange)      ; resolution or monitor changes
OnMessage(DllCall("RegisterWindowMessage", "Str", "TaskbarCreated", "UInt"), OnDisplayChange)  ; Explorer restarted
SetTimer(HealHotkeys, 60000)            ; and quietly once a minute, just in case

; Some apps (Discord) reset their border line when they gain focus, so snapped windows
; get their square, borderless look re-applied whenever the focus changes.
DllCall("RegisterShellHookWindow", "Ptr", A_ScriptHwnd)
OnMessage(DllCall("RegisterWindowMessage", "Str", "SHELLHOOK", "UInt"), OnShellHook)

; ------------------------------------------------------------
; SELF-HEALING HANDLERS
; Message handlers only schedule the work, so they return to Windows instantly.
; ------------------------------------------------------------

OnSessionChange(wParam, *) {
    if wParam = 1 || wParam = 3 || wParam = 8      ; console/remote connect, unlock
        SetTimer(HealAfterWake, -1500)
}

OnPowerChange(wParam, *) {
    if wParam = 7 || wParam = 0x12                 ; resumed from sleep
        SetTimer(HealAfterWake, -3000)
}

OnDisplayChange(*) {
    SetTimer(HealAfterDisplayChange, -1500)        ; re-arming resets the countdown, so bursts run once
}

OnShellHook(wParam, *) {
    if (wParam = 4 || wParam = 0x8004) && Managed.Count    ; HSHELL_WINDOWACTIVATED / RUDEAPPACTIVATED
        SetTimer(RefreshTileLook, -80)
}

; The shell hook misses windows that get the focus as they open, so the black bars go by this event.
DllCall("SetWinEventHook", "UInt", 0x3, "UInt", 0x3, "Ptr", 0, "Ptr", CallbackCreate(OnForeground, , 7)  ; EVENT_SYSTEM_FOREGROUND
    , "UInt", 0, "UInt", 0, "UInt", 0, "Ptr")

OnForeground(*) {
    if Managed.Count
        SetTimer(RefreshBars, -10)
}

RefreshBars() {
    for hwnd in Array(Managed*)
        if DllCall("IsWindow", "Ptr", hwnd) && !IsHung(hwnd)
            UpdateBars(hwnd)
}

RefreshTileLook() {
    if !BORDERLESS
        return
    for hwnd in Array(Managed*)
        if DllCall("IsWindow", "Ptr", hwnd) && !IsHung(hwnd) {
            SetTileLook(hwnd, true)
            if PutFrameBack(hwnd) && IsStillPlaced(hwnd, 64)    ; its frame can make it a bit bigger
                try HandleFrameBack(hwnd)
            UpdateBars(hwnd)
        } else
            DropBars(Managed[hwnd])
}

; Re-register every hotkey with Windows. Cheap, and repairs a lost registration.
HealHotkeys() {
    for hk in HOTKEYS
        try Hotkey(hk, "Off"), Hotkey(hk, "On")
}

HealAfterWake() {
    Critical "On"
    SetDpiAware()
    HealHotkeys()
    PruneDead()
    if TaskbarHidden
        try EnforceHidden()
    RepositionDimmers()
}

HealAfterDisplayChange() {
    Critical "On"
    SetDpiAware()
    HealHotkeys()
    if TaskbarHidden {
        try EnforceHidden(true)                    ; re-hides a restarted taskbar and re-fits windows
    } else {
        try RelayoutAll()
    }
    RepositionDimmers()
}

; ============================================================
; WINDOW SLOTS
; ============================================================

; asIs: center the window without resizing it. Some older games never notice that their window
; changed, so the picture gets stretched and the mouse ends up beside what it points at. They
; keep their title bar too, covered by the black area around them.
SnapToggle(slot, asIs := false) {
    PruneDead()
    hwnd := GetTargetWindow()
    if !hwnd
        return
    if IsHung(hwnd) {
        Notify("That window isn't responding, so it was left alone.")
        return
    }

    ; Snapped the other way before -> start over from how it was.
    if Managed.Has(hwnd) && Managed[hwnd].asIs != asIs
        Release(hwnd)

    ; Same slot again AND still where we put it -> put it back.
    ; (If you moved/maximized it since, the press re-snaps it instead.)
    if Managed.Has(hwnd) && Managed[hwnd].slot = slot && IsStillPlaced(hwnd) {
        Release(hwnd)
        return
    }

    ; Slot taken by another window -> give that one its old place back.
    occupant := Slots[slot]
    if occupant && occupant != hwnd
        Release(occupant)

    if Managed.Has(hwnd) {
        old := Managed[hwnd].slot
        if old != "" && Slots[old] = hwnd
            Slots[old] := 0
    } else {
        Capture(hwnd)
    }

    Managed[hwnd].slot := slot
    Managed[hwnd].asIs := asIs
    Slots[slot] := hwnd

    ok := PlaceInSlot(hwnd)

    if WinExist("A") != hwnd
        try WinActivate(hwnd)

    if !ok
        Notify("That window wouldn't move."
            . (A_IsAdmin ? "" : "`nIf it runs as admin, set RUN_AS_ADMIN := true in the script."))
}

; Remember how the window looked before we touched it.
Capture(hwnd) {
    wp := Buffer(44, 0)
    NumPut("UInt", 44, wp, 0)
    DllCall("GetWindowPlacement", "Ptr", hwnd, "Ptr", wp)
    Managed[hwnd] := {slot: "", style: GetStyle(hwnd), placement: wp, placedRect: "",
        selfDrawn: "", keepsFrame: false, frameReturns: 0, asIs: false, bars: 0, maxLayout: false, corner: GetCornerPreference(hwnd), clipped: false, pid: 0}
}

PlaceInSlot(hwnd) {
    info := Managed[hwnd]

    ; Pick the monitor BEFORE un-maximizing (the normal position may be on another screen).
    GetWindowMonitor(hwnd, &mon, &work)
    if info.asIs
        work := mon                                     ; may be too tall to fit above the taskbar
    target := SlotRect(info.slot, work, mon)

    ; Maximized/minimized windows fight being moved (Chrome, Office...) -> restore first,
    ; except windows that are snapped maximized on purpose (see MAXIMIZED_LAYOUT).
    state := WinGetMinMax(hwnd)
    if state = -1 || (state = 1 && (info.selfDrawn = "" || !info.maxLayout)) {
        DllCall("ShowWindow", "Ptr", hwnd, "Int", 9)   ; SW_RESTORE
        Sleep 30
    }
    if info.clipped
        Unclip(hwnd)                                    ; an old clip would cut the new size

    if info.asIs {
        info.selfDrawn := info.keepsFrame := true
        c := GetContentRect(hwnd)
        target := {x: target.x + Max(target.w - c.w, 0) // 2, y: target.y + Max(target.h - c.h, 0) // 2, w: c.w, h: c.h}
    }
    ; Checked once, on a restored window that still has its own frame.
    if info.selfDrawn = "" {
        info.selfDrawn := IsSelfDrawn(hwnd)
        info.maxLayout := BORDERLESS && info.selfDrawn && UsesMaximizedLayout(hwnd)
    }
    ; Maximize first; a maximized window can then be sized freely and stays maximized.
    if info.maxLayout && WinGetMinMax(hwnd) != 1 {
        DllCall("ShowWindow", "Ptr", hwnd, "Int", 3)   ; SW_MAXIMIZE
        Sleep 30
    }

    if BORDERLESS && !info.asIs {
        ; Apps that draw their own title bar keep their frame: stripped, they leave a grey
        ; band around themselves (Chromium) or Windows paints a classic Windows 98-style
        ; title bar over them whenever they're activated (Notepad, Explorer...).
        SetFrame(hwnd, info.selfDrawn ? FRAME_BITS : 0)
    }

    ; Some apps adjust themselves right after a move/restyle, so verify and retry.
    ok := false
    loop 4 {
        MoveVisible(hwnd, target, info.selfDrawn, info.keepsFrame)
        v := FittedRect(hwnd, info.selfDrawn)
        ; Size tolerance is loose on purpose: terminals etc. snap to whole text cells.
        if Abs(v.x - target.x) <= 4 && Abs(v.y - target.y) <= 4
            && Abs(v.w - target.w) <= 40 && Abs(v.h - target.h) <= 40 {
            ok := true
            break
        }
        Sleep 40
    }

    if PutFrameBack(hwnd)
        return HandleFrameBack(hwnd)
    if info.keepsFrame
        CenterInSlot(hwnd, target)

    info.placedRect := FittedRect(hwnd, info.selfDrawn)
    ; After the move: restyling/moving can make Windows reset the border line,
    ; and some apps (Discord) reset it again a moment later, so repeat it shortly.
    if BORDERLESS {
        SetTileLook(hwnd, true)
        SetTimer(RefreshTileLook, -300)
        if info.selfDrawn
            ClipToContent(hwnd)
        UpdateBars(hwnd)
    }
    Redraw(hwnd)
    return ok
}

Release(hwnd) {
    if !Managed.Has(hwnd)
        return
    info := Managed.Delete(hwnd)
    DropBars(info)
    if info.slot != "" && Slots[info.slot] = hwnd
        Slots[info.slot] := 0
    UnwatchUnused()
    if !DllCall("IsWindow", "Ptr", hwnd) || IsHung(hwnd)
        return
    if info.clipped
        Unclip(hwnd)

    ; Put back only the frame bits we changed (not min/max bits from capture time).
    ; If the window was already damaged when we first grabbed it (e.g. stripped by another
    ; tool), give it a full standard frame instead, so it can resize again.
    if IsDamagedStyle(info.style)
        SetFrame(hwnd, FULL_FRAME, FULL_FRAME)
    else
        SetFrame(hwnd, info.style & FRAME_BITS)
    SetTileLook(hwnd, false, info.corner)
    ; Snapped maximized: un-maximize first, or maximizing it back below would change nothing.
    if info.maxLayout && WinGetMinMax(hwnd) = 1
        DllCall("ShowWindow", "Ptr", hwnd, "Int", 4)    ; SW_SHOWNOACTIVATE

    wp := info.placement
    flags := NumGet(wp, 4, "UInt")
    showCmd := NumGet(wp, 8, "UInt")
    if showCmd = 3 || (showCmd = 2 && (flags & 2))
        showCmd := 3                                    ; was maximized -> maximize again
    else
        showCmd := 4                                    ; SW_SHOWNOACTIVATE: don't steal focus
    NumPut("UInt", showCmd, wp, 8)
    DllCall("SetWindowPlacement", "Ptr", hwnd, "Ptr", wp)
    Redraw(hwnd)
}

ReleaseAll() {
    for hwnd in Array(Managed*)
        try Release(hwnd)
    for slot in ["left", "center", "right"]
        Slots[slot] := 0
    UnwatchAll()
}

; Re-fit snapped windows after the work area changed (taskbar hidden/shown).
RelayoutAll() {
    PruneDead()
    for hwnd in Array(Managed*)
        try {
            if WinGetMinMax(hwnd) != -1 && !IsHung(hwnd)
                PlaceInSlot(hwnd)
        }
}

IsStillPlaced(hwnd, tolerance := 4) {
    r := Managed[hwnd].placedRect
    if !IsObject(r) || WinGetMinMax(hwnd) != (Managed[hwnd].maxLayout ? 1 : 0)
        return false
    v := FittedRect(hwnd, Managed[hwnd].selfDrawn)
    return Abs(v.x - r.x) <= tolerance && Abs(v.y - r.y) <= tolerance
        && Abs(v.w - r.w) <= tolerance && Abs(v.h - r.h) <= tolerance
}

PruneDead() {
    for hwnd in Array(Managed*)
        if !DllCall("IsWindow", "Ptr", hwnd)
            DropBars(Managed.Delete(hwnd))
    for slot, hwnd in Slots.Clone()
        if hwnd && !Managed.Has(hwnd)
            Slots[slot] := 0
    UnwatchUnused()
}

; The center slot's width: the setting, or (auto) 16:9 at the monitor's full height on
; ultrawides. Uses the full height, not the work area's, so hiding/showing the taskbar
; doesn't change it, and with the taskbar hidden the center is an exact 16:9 screen.
CenterWidth(work, mon) {
    if CENTER_RATIO != "auto"
        return Round(work.w * CENTER_RATIO)
    w := Round(mon.h * 16 / 9)
    return mon.w / mon.h >= 2.2 && w < work.w ? w : Round(work.w / 3)   ; 21:9 is 2.33-2.4
}

; work = the usable area to split (monitor minus taskbar), mon = the whole monitor.
SlotRect(slot, work, mon) {
    centerW := CenterWidth(work, mon)
    leftW := (work.w - centerW) // 2
    rightW := work.w - centerW - leftW                      ; gets the odd pixel, if any
    switch slot {
        case "left":  return {x: work.x, y: work.y, w: leftW, h: work.h}
        case "right": return {x: work.x + work.w - rightW, y: work.y, w: rightW, h: work.h}
        default:      return {x: work.x + leftW, y: work.y, w: centerW, h: work.h}
    }
}

GetTargetWindow() {
    static excluded := Map(
        "Shell_TrayWnd", 1, "Shell_SecondaryTrayWnd", 1, "Progman", 1, "WorkerW", 1,
        "Windows.UI.Core.CoreWindow", 1, "XamlExplorerHostIslandWindow", 1,
        "NotifyIconOverflowWindow", 1, "TopLevelWindowForOverflowXamlIsland", 1,
        "MultitaskingViewFrame", 1, "ForegroundStaging", 1, "tooltips_class32", 1)
    hwnd := WinExist("A")
    if !hwnd || !DllCall("IsWindowVisible", "Ptr", hwnd) || IsDimmer(hwnd)
        return 0
    try cls := WinGetClass(hwnd)
    catch
        return 0
    return excluded.Has(cls) ? 0 : hwnd
}

; ============================================================
; TASKBAR
;
; Hidden = completely gone: nothing pops up when the mouse hits the bottom
; edge, and apps get the full screen height.
; While hidden, a watchdog re-hides it if Windows brings it back on its own
; (Win key, Explorer restart, display change...).
; ============================================================

ToggleTaskbar() {
    if TaskbarHidden
        ShowTaskbar()
    else
        HideTaskbar()
}

HideTaskbar() {
    global TaskbarHidden, SavedWorkAreas
    SavedWorkAreas := []
    for hMon in TaskbarMonitors() {
        MonitorRects(hMon, &mon, &work)
        SavedWorkAreas.Push(work)
    }
    TaskbarHidden := true
    EnforceHidden(true)
    SetTimer(TaskbarWatchdog, 250)
}

ShowTaskbar(relayout := true) {
    global TaskbarHidden
    SetTimer(TaskbarWatchdog, 0)
    TaskbarHidden := false
    for work in SavedWorkAreas
        SetWorkArea(work)
    for h in TrayWindows()
        DllCall("ShowWindowAsync", "Ptr", h, "Int", 8)   ; SW_SHOWNA; async = never waits on Explorer
    NotifyWorkAreaChanged()
    if relayout
        RelayoutAll()
}

; Hide the bars and hand their space to apps. initial = this is the Alt+Down press itself.
EnforceHidden(initial := false) {
    static lastBroadcast := 0
    for h in TrayWindows()
        if DllCall("IsWindowVisible", "Ptr", h)
            DllCall("ShowWindowAsync", "Ptr", h, "Int", 0)   ; SW_HIDE; async = never waits on Explorer

    changed := false
    for hMon in TaskbarMonitors() {
        MonitorRects(hMon, &mon, &work)
        if work.x != mon.x || work.y != mon.y || work.w != mon.w || work.h != mon.h {
            SetWorkArea(mon)
            changed := true
        }
    }

    ; Rate-limited so we never get into a tug-of-war with Explorer.
    if initial || (changed && A_TickCount - lastBroadcast > 2000) {
        NotifyWorkAreaChanged()
        lastBroadcast := A_TickCount
    }
    if initial || changed
        RelayoutAll()
}

TaskbarWatchdog() {
    Critical "On"
    if TaskbarHidden
        try EnforceHidden()
}

TrayWindows() {
    list := []
    if h := WinExist("ahk_class Shell_TrayWnd")
        list.Push(h)
    for h in WinGetList("ahk_class Shell_SecondaryTrayWnd")
        list.Push(h)
    return list
}

; Monitors that have a taskbar on them.
TaskbarMonitors() {
    mons := Map()
    for h in TrayWindows()
        mons[DllCall("MonitorFromWindow", "Ptr", h, "UInt", 2, "Ptr")] := true
    return mons
}

SetWorkArea(r) {
    rect := Buffer(16, 0)
    NumPut("Int", r.x, "Int", r.y, "Int", r.x + r.w, "Int", r.y + r.h, rect)
    DllCall("SystemParametersInfo", "UInt", 0x2F, "UInt", 0, "Ptr", rect, "UInt", 0)   ; SPI_SETWORKAREA
}

; Tell apps the work area changed. SendNotifyMessage returns immediately,
; so one frozen app can't stall the script (that was a big cause of the old flakiness).
NotifyWorkAreaChanged() {
    DllCall("SendNotifyMessage", "Ptr", 0xFFFF, "UInt", 0x1A, "Ptr", 0x2F, "Ptr", 0)
}

; ============================================================
; DIMMERS (darken the left / right slot of the primary monitor)
; ============================================================

CycleDimmer(side) {
    d := Dimmers[side]
    if !d.gui {
        d.gui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 -DPIScale")  ; E0x20 = click-through
        d.gui.BackColor := "000000"
    }

    d.level := Mod(d.level + 1, DARKNESS_LEVELS.Length + 1)
    if d.level = 0 {
        d.gui.Hide()
        return
    }
    ShowDimmer(side)
}

ShowDimmer(side) {
    d := Dimmers[side]
    MonitorRects(DllCall("MonitorFromPoint", "Int64", 0, "UInt", 1, "Ptr"), &mon, &work)
    r := SlotRect(side, mon, mon)
    WinSetTransparent(DARKNESS_LEVELS[d.level], d.gui)
    d.gui.Show("NA x" r.x " y" r.y " w" r.w " h" r.h)   ; NA = never steal focus
}

; Put active dimmers back in place and on top (after unlock, monitor changes...).
RepositionDimmers() {
    for side, d in Dimmers
        if d.gui && d.level
            try ShowDimmer(side)
}

HideDimmers() {
    for side, d in Dimmers {
        d.level := 0
        if d.gui
            d.gui.Hide()
    }
}

IsDimmer(hwnd) {
    for side, d in Dimmers
        if d.gui && d.gui.Hwnd = hwnd
            return true
    return false
}

; ============================================================
; RESET / EXIT
; ============================================================

ResetAll() {
    HealHotkeys()
    ReleaseAll()
    HideDimmers()
    tray := WinExist("ahk_class Shell_TrayWnd")
    if TaskbarHidden || (tray && !DllCall("IsWindowVisible", "Ptr", tray))
        ShowTaskbar(false)
    Notify("ultrawideTools: reset")
}

; Never leave windows borderless or the taskbar hidden when the script exits.
Cleanup(*) {
    Critical "On"
    try ReleaseAll()
    try {
        if TaskbarHidden
            ShowTaskbar(false)
    }
}

; ============================================================
; HELPERS
; ============================================================

SetDpiAware() {
    ; Per-monitor DPI aware: all coordinates are real pixels, even with Windows scaling.
    try DllCall("SetThreadDpiAwarenessContext", "Ptr", -4, "Ptr")
}

; A frozen app would block every call that talks to its window, freezing this script too.
IsHung(hwnd) => DllCall("IsHungAppWindow", "Ptr", hwnd)

GetStyle(hwnd) => DllCall(A_PtrSize = 8 ? "GetWindowLongPtr" : "GetWindowLong", "Ptr", hwnd, "Int", -16, "Ptr")

; Windows always gives normal app windows a title bar when they're created, so a normal
; (non-popup, non-child) window with none at all was stripped by something afterwards.
IsDamagedStyle(style) => !(style & (WS_POPUP | WS_CHILD)) && !(style & WS_CAPTION)

; Sets the bits in mask to frameBits (mask 0 = title bar + resize border).
SetFrame(hwnd, frameBits, mask := 0) {
    if !mask
        mask := FRAME_BITS
    style := GetStyle(hwnd)
    newStyle := (style & ~mask) | frameBits
    if newStyle != style
        DllCall(A_PtrSize = 8 ? "SetWindowLongPtr" : "SetWindowLong", "Ptr", hwnd, "Int", -16, "Ptr", newStyle, "Ptr")
    DllCall("SetWindowPos", "Ptr", hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0
        , "UInt", SWP_NOSIZE | SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED)
}

; Did a snapped window get its title bar back after it was taken away?
PutFrameBack(hwnd) => BORDERLESS && !Managed[hwnd].selfDrawn && (GetStyle(hwnd) & WS_CAPTION) = WS_CAPTION

; Some games (Deus Ex: Revision) put their title bar back whenever they're resized or activated.
; Take it away once more, as some only do it once. If it comes back again, let them keep it, and
; treat them like a self-drawn app: fitted by their content, the frame clipped off.
HandleFrameBack(hwnd) {
    info := Managed[hwnd]
    if ++info.frameReturns > 1
        info.selfDrawn := info.keepsFrame := true
    return PlaceInSlot(hwnd)
}

; Windows doesn't let a window with a title bar size itself to much more than the screen's height, so
; a game that keeps its frame can end up a little short without it. Such a game is centered in its
; slot, with a black bar above and below for as long as it's there.
CenterInSlot(hwnd, slot) {
    c := GetContentRect(hwnd), wr := Buffer(16, 0)
    if c.h < slot.h && DllCall("GetWindowRect", "Ptr", hwnd, "Ptr", wr)
        DllCall("SetWindowPos", "Ptr", hwnd, "Ptr", 0, "Int", NumGet(wr, 0, "Int")
            , "Int", NumGet(wr, 4, "Int") + slot.y + (slot.h - c.h) // 2 - c.y, "Int", 0, "Int", 0
            , "UInt", SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOOWNERZORDER | SWP_NOSENDCHANGING)
}

UpdateBars(hwnd) {
    info := Managed[hwnd]
    if !info.keepsFrame
        return
    GetWindowMonitor(hwnd, &mon, &work)
    slot := SlotRect(info.slot, info.asIs ? mon : work, mon), c := GetContentRect(hwnd)
    above := c.y - slot.y, below := slot.y + slot.h - (c.y + c.h)
    if (above <= 0 && below <= 0 && c.w >= slot.w) || !IsStillPlaced(hwnd)
        return DropBars(info)
    if !info.bars
        info.bars := {top: BlackBar(), bottom: BlackBar()}

    ; The top bar covers the game's title bar, so it goes in front: above everything while the game
    ; is active (a click can raise the game), otherwise right above the game, so that it doesn't
    ; cover other windows. The bottom bar goes behind the game.
    v := GetVisibleRect(hwnd)                                                       ; the title bar is 1 px wider on each side
    if v.w < slot.w
        v.x := slot.x, v.w := slot.w
    if WinExist("A") = hwnd {
        PlaceBar(info.bars.top, -1, v.x, slot.y, v.w, above)                  ; HWND_TOPMOST
    } else {
        PlaceBar(info.bars.top, -2, v.x, slot.y, v.w, above)                  ; HWND_NOTOPMOST
        prev := DllCall("GetWindow", "Ptr", hwnd, "UInt", 3, "Ptr")                 ; GW_HWNDPREV
        if prev && prev != info.bars.top.Hwnd && !(WinGetExStyle(prev) & 0x8)       ; WS_EX_TOPMOST
            PlaceBar(info.bars.top, prev, v.x, slot.y, v.w, above)
    }
    if info.asIs                                                                    ; can be narrower too: black all around
        PlaceBar(info.bars.bottom, hwnd, slot.x, slot.y, slot.w, slot.h)
    else
        PlaceBar(info.bars.bottom, hwnd, slot.x, c.y + c.h, slot.w, below)
}

; Click-through, and never takes the focus.
BlackBar() {
    bar := Gui("-Caption +ToolWindow +E0x08000020 -DPIScale")
    bar.BackColor := "000000"
    return bar
}

PlaceBar(bar, after, x, y, w, h) {
    DllCall("SetWindowPos", "Ptr", bar.Hwnd, "Ptr", after, "Int", x, "Int", y, "Int", w, "Int", Max(h, 0)
        , "UInt", SWP_NOACTIVATE | SWP_NOOWNERZORDER | (h > 0 ? 0x40 : 0x80))       ; show / hide
}

DropBars(info) {
    if info.bars
        info.bars.top.Destroy(), info.bars.bottom.Destroy(), info.bars := 0
}
; Does the app draw its own title bar? A real Windows title bar sits above the content
; (~30 px); an app that draws its own has its content start at the very top (0-1 px).
IsSelfDrawn(hwnd) {
    try {
        if SELF_DRAWN_CLASSES.Has(WinGetClass(hwnd))
            return true
    }
    if !(GetStyle(hwnd) & WS_CAPTION)
        return false
    wr := Buffer(16, 0)
    if !DllCall("GetWindowRect", "Ptr", hwnd, "Ptr", wr)
        return false
    c := GetContentRect(hwnd)
    return c.w > 0 && c.h > 0 && c.y - NumGet(wr, 4, "Int") <= 1
}

UsesMaximizedLayout(hwnd) {
    try return MAXIMIZED_LAYOUT.Has(WinGetClass(hwnd))
    return false
}

; Move so the VISIBLE window (excluding Windows 11's invisible resize borders) fills r exactly.
; Self-drawn apps are fitted by their content instead; the frame around it is pushed just
; past the slot edges, where the clip cuts it off. Windows normally limits a window with a title
; bar to about the screen's height; unlimited lets the content alone be that tall.
MoveVisible(hwnd, r, selfDrawn := false, unlimited := false) {
    wr := Buffer(16, 0)
    l := t := rr := b := 0
    if DllCall("GetWindowRect", "Ptr", hwnd, "Ptr", wr) {
        w := RectAt(wr, 0)
        v := FittedRect(hwnd, selfDrawn)
        l  := v.x - w.x
        t  := v.y - w.y
        rr := (w.x + w.w) - (v.x + v.w)
        b  := (w.y + w.h) - (v.y + v.h)
        if Min(l, t, rr, b) < 0 || Max(l, t, rr, b) > 64
            l := t := rr := b := 0
    }
    DllCall("SetWindowPos", "Ptr", hwnd, "Ptr", 0
        , "Int", r.x - l, "Int", r.y - t, "Int", r.w + l + rr, "Int", r.h + t + b
        , "UInt", SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOOWNERZORDER | SWP_FRAMECHANGED
            | (unlimited ? SWP_NOSENDCHANGING : 0))
}

GetVisibleRect(hwnd) {
    buf := Buffer(16, 0)
    if DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", hwnd, "UInt", 9, "Ptr", buf, "UInt", 16) != 0
        DllCall("GetWindowRect", "Ptr", hwnd, "Ptr", buf)
    return RectAt(buf, 0)
}

; The part of the window that should fill the slot.
FittedRect(hwnd, selfDrawn) => selfDrawn ? GetContentRect(hwnd) : GetVisibleRect(hwnd)

; Where the app actually draws, in screen pixels.
GetContentRect(hwnd) {
    cr := Buffer(16, 0), pt := Buffer(8, 0)
    if !DllCall("GetClientRect", "Ptr", hwnd, "Ptr", cr) || !DllCall("ClientToScreen", "Ptr", hwnd, "Ptr", pt)
        return GetVisibleRect(hwnd)
    return {x: NumGet(pt, 0, "Int"), y: NumGet(pt, 4, "Int"), w: NumGet(cr, 8, "Int"), h: NumGet(cr, 12, "Int")}
}

; Windows 11 rounds window corners and draws a 1 px border line around them.
; Snapped: square corners, no line. Released: the app's own corners, default line.
SetTileLook(hwnd, tiled, corner := 0) {
    v := Buffer(4, 0)
    NumPut("Int", tiled ? 1 : corner, v)                              ; 1 = DWMWCP_DONOTROUND
    DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", 33, "Ptr", v, "UInt", 4)
    NumPut("UInt", tiled ? 0xFFFFFFFE : 0xFFFFFFFF, v)                ; DWMWA_COLOR_NONE / DEFAULT
    DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", 34, "Ptr", v, "UInt", 4)
}

; A self-drawn app's frame reaches 6-8 px past its content, into the next slot, where its
; invisible resize edge would catch clicks meant for the window there. Clipping the window
; to its content takes that away. The clip is dropped whenever the window leaves its slot
; (dragged, minimized, maximized to the full screen) and put back when it returns.
ClipToContent(hwnd) {
    if !Managed.Has(hwnd) || IsHung(hwnd)
        return
    wr := Buffer(16, 0)
    if !DllCall("GetWindowRect", "Ptr", hwnd, "Ptr", wr)
        return
    w := RectAt(wr, 0), c := GetContentRect(hwnd)
    rgn := DllCall("gdi32\CreateRectRgn", "Int", c.x - w.x, "Int", c.y - w.y
        , "Int", c.x - w.x + c.w, "Int", c.y - w.y + c.h, "Ptr")
    if DllCall("SetWindowRgn", "Ptr", hwnd, "Ptr", rgn, "Int", true)
        Managed[hwnd].clipped := true                   ; Windows owns the region now
    else
        DllCall("gdi32\DeleteObject", "Ptr", rgn)
    WatchWindow(hwnd)
}

Unclip(hwnd) {
    if Managed.Has(hwnd)
        Managed[hwnd].clipped := false
    if !IsHung(hwnd)
        DllCall("SetWindowRgn", "Ptr", hwnd, "Ptr", 0, "Int", true)
}

; One move/resize listener per app (not system-wide, so mouse moves elsewhere cost nothing).
; It's removed again as soon as that app has no snapped windows left.
WatchWindow(hwnd) {
    static cb := CallbackCreate(OnWindowLocation, , 7)
    try pid := WinGetPID(hwnd)
    catch
        return
    Managed[hwnd].pid := pid
    if !ClipHooks.Has(pid)
        ClipHooks[pid] := DllCall("SetWinEventHook", "UInt", 0x800B, "UInt", 0x800B   ; EVENT_OBJECT_LOCATIONCHANGE
            , "Ptr", 0, "Ptr", cb, "UInt", pid, "UInt", 0, "UInt", 0, "Ptr")         ; out of context
}

; Remove the listeners of apps that no longer have a snapped window.
UnwatchUnused() {
    inUse := Map()
    for hwnd, info in Managed
        if info.pid
            inUse[info.pid] := true
    for pid, hook in ClipHooks.Clone()
        if !inUse.Has(pid) {
            DllCall("UnhookWinEvent", "Ptr", hook)
            ClipHooks.Delete(pid)
        }
}

UnwatchAll() {
    for pid, hook in ClipHooks
        DllCall("UnhookWinEvent", "Ptr", hook)
    ClipHooks.Clear()
}

OnWindowLocation(hook, event, hwnd, idObject, idChild, thread, time) {
    if idObject = 0 && Managed.Has(hwnd)                ; the window itself, not a caret/cursor
        SetTimer(CheckClips, -50)                       ; a drag sends dozens; check once
}

CheckClips() {
    for hwnd, info in Managed.Clone() {
        if !info.selfDrawn || !DllCall("IsWindow", "Ptr", hwnd)
            continue
        placed := IsStillPlaced(hwnd)
        if info.clipped && !placed
            Unclip(hwnd)
        else if !info.clipped && placed && BORDERLESS
            ClipToContent(hwnd)
        UpdateBars(hwnd)
    }
}

GetCornerPreference(hwnd) {
    v := Buffer(4, 0)
    if DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", hwnd, "UInt", 33, "Ptr", v, "UInt", 4) != 0
        return 0
    return NumGet(v, 0, "Int")
}

GetWindowMonitor(hwnd, &mon, &work) {
    MonitorRects(DllCall("MonitorFromWindow", "Ptr", hwnd, "UInt", 2, "Ptr"), &mon, &work)
}

MonitorRects(hMon, &mon, &work) {
    mi := Buffer(40, 0)
    NumPut("UInt", 40, mi, 0)
    DllCall("GetMonitorInfo", "Ptr", hMon, "Ptr", mi)
    mon := RectAt(mi, 4)
    work := RectAt(mi, 20)
}

RectAt(buf, off) {
    x := NumGet(buf, off, "Int"), y := NumGet(buf, off + 4, "Int")
    return {x: x, y: y, w: NumGet(buf, off + 8, "Int") - x, h: NumGet(buf, off + 12, "Int") - y}
}

Redraw(hwnd) {
    ; RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN | RDW_FRAME
    DllCall("RedrawWindow", "Ptr", hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x1 | 0x4 | 0x80 | 0x400)
}

Notify(msg, ms := 2500) {
    ToolTip(msg)
    SetTimer(() => ToolTip(), -ms)
}
