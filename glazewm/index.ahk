#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon

~LWin::Send "{Blind}{vkE8}"
~RWin::Send "{Blind}{vkE8}"

$!Space:: {
    Send "{LAlt up}{RAlt up}"
    SwitchLayout()
}

SwitchLayout() {
    hwnd := DllCall("GetForegroundWindow", "ptr")
    target := hwnd ? FocusedControl(hwnd) : 0
    next := target ? NextLayout(target) : 0
    if (!next) {
        Send "#{Space}"
        return
    }

    DllCall("PostMessageW", "ptr", target, "uint", 0x0050, "ptr", 0, "ptr", next)
    if (target != hwnd)
        DllCall("PostMessageW", "ptr", hwnd, "uint", 0x0050, "ptr", 0, "ptr", next)
    DllCall("PostMessageW", "ptr", 0xFFFF, "uint", 0x0050, "ptr", 0, "ptr", next)

    loop 10 {
        Sleep 25
        if (CurrentLayout(target) = next)
            return
    }
    Send "#{Space}"
}

FocusedControl(hwnd) {
    size := A_PtrSize = 8 ? 72 : 48
    info := Buffer(size, 0)
    NumPut("uint", size, info, 0)
    tid := DllCall("GetWindowThreadProcessId", "ptr", hwnd, "ptr", 0, "uint")
    if (DllCall("GetGUIThreadInfo", "uint", tid, "ptr", info)) {
        focus := NumGet(info, A_PtrSize = 8 ? 16 : 12, "ptr")
        if (focus)
            return focus
    }
    return hwnd
}

CurrentLayout(hwnd) {
    tid := DllCall("GetWindowThreadProcessId", "ptr", hwnd, "ptr", 0, "uint")
    return DllCall("GetKeyboardLayout", "uint", tid, "ptr")
}

NextLayout(hwnd) {
    count := DllCall("GetKeyboardLayoutList", "int", 0, "ptr", 0, "int")
    if (count < 2)
        return 0

    list := Buffer(count * A_PtrSize, 0)
    DllCall("GetKeyboardLayoutList", "int", count, "ptr", list)

    current := CurrentLayout(hwnd)
    index := 0
    loop count {
        if (NumGet(list, (A_Index - 1) * A_PtrSize, "ptr") = current) {
            index := A_Index
            break
        }
    }
    return NumGet(list, Mod(index, count) * A_PtrSize, "ptr")
}

~*LAlt::MaskAlt(true)
~*RAlt::MaskAlt(true)
~*LAlt up::MaskAlt(false)
~*RAlt up::MaskAlt(false)

MaskAlt(down) {
    static masked := false
    if (!down) {
        masked := false
        return
    }
    if (masked)
        return
    masked := true
    Send "{Blind}{F13}"
}

#HotIf GetKeyState("Shift", "P")
LCtrl & Tab::ShiftAltTab
#HotIf

LCtrl & Tab::AltTab

#HotIf WinActive("ahk_exe zen.exe")
!Tab::Send "^{Tab}"
!+Tab::Send "^+{Tab}"
#HotIf

#HotIf WinActive("ahk_exe WindowsTerminal.exe") || WinActive("ahk_exe optimum.exe")
<#h::HerdrNav("tab prev")
<#l::HerdrNav("tab next")
<#k::HerdrNav("workspace prev")
<#j::HerdrNav("workspace next")
<#+k::HerdrNav("agent prev")
<#+j::HerdrNav("agent next")
<#+h::HerdrNav("pane left")
<#+l::HerdrNav("pane right")
#HotIf

#HotIf SlotKeysOn() && SlotSpace("GlazeWmEveSpace")
$Left::SignalSlots("GlazeWmEvePrev")
$Right::SignalSlots("GlazeWmEveNext")
#HotIf

#HotIf SlotKeysOn() && SlotSpace("GlazeWmZenSpace")
$Left::SignalSlots("GlazeWmZenPrev")
$Right::SignalSlots("GlazeWmZenNext")
#HotIf

#HotIf SlotKeysOn() && SlotSpace("GlazeWmCommSpace")
$Left::SignalSlots("GlazeWmCommPrev")
$Right::SignalSlots("GlazeWmCommNext")
#HotIf

<#Up::SetSlotKeys(true)
<#Down::SetSlotKeys(false)

SlotKeys() {
    static handle := DllCall("CreateEventW", "ptr", 0, "int", 1, "int", 1, "str", "GlazeWmSlotKeys", "ptr")
    return handle
}

SlotKeysOn() {
    return DllCall("WaitForSingleObject", "ptr", SlotKeys(), "uint", 0) = 0
}

SetSlotKeys(on) {
    DllCall(on ? "SetEvent" : "ResetEvent", "ptr", SlotKeys())
    for name in ["GlazeWmEveRedraw", "GlazeWmZenRedraw", "GlazeWmCommRedraw"]
        SignalSlots(name)
}

SlotSpace(name) {
    event := DllCall("OpenEventW", "uint", 0x00100000, "int", 0, "str", name, "ptr")
    if (!event)
        return false
    active := DllCall("WaitForSingleObject", "ptr", event, "uint", 0) = 0
    DllCall("CloseHandle", "ptr", event)
    return active
}

SignalSlots(name) {
    semaphore := DllCall("OpenSemaphoreW", "uint", 0x0002, "int", 0, "str", name, "ptr")
    if (!semaphore)
        return
    DllCall("ReleaseSemaphore", "ptr", semaphore, "int", 1, "ptr", 0)
    DllCall("CloseHandle", "ptr", semaphore)
}

HerdrNav(cmd) {
    static ready := DllCall("Ws2_32\WSAStartup", "ushort", 0x0202, "ptr", Buffer(408, 0))
    sock := DllCall("Ws2_32\socket", "int", 2, "int", 1, "int", 6, "ptr")
    addr := Buffer(16, 0)
    NumPut("ushort", 2, "ushort", DllCall("Ws2_32\htons", "ushort", 47391, "ushort"), "uint", 0x0100007F, addr)
    if (DllCall("Ws2_32\connect", "ptr", sock, "ptr", addr, "int", 16) = 0) {
        msg := Buffer(StrPut(cmd "`n", "UTF-8"))
        StrPut(cmd "`n", msg, "UTF-8")
        DllCall("Ws2_32\send", "ptr", sock, "ptr", msg, "int", msg.Size - 1, "int", 0)
        DllCall("Ws2_32\closesocket", "ptr", sock)
        return
    }
    DllCall("Ws2_32\closesocket", "ptr", sock)
    SetTimer(() => Run('wsl.exe -e /home/kremeshnoi/.local/bin/herdr-nav ' cmd, , "Hide"), -1)
}
