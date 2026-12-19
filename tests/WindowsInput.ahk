#Requires AutoHotkey v2.0
#Include ..\src\RukiaBinder.ahk

; Interactive smoke test. Use a disposable Windows session without other clipboard users.
original := 0
testClipboard := "452901"
try {
    window := Gui("+AlwaysOnTop", "Rukia Binder input test")
    field := window.AddEdit("w520 r5")
    window.Show()
    WinActivate("ahk_id " window.Hwnd)
    if !WinWaitActive("ahk_id " window.Hwnd, , 3)
        throw Error("The test input window could not receive focus")
    field.Focus()
    original := ClipboardAll()
    A_Clipboard := testClipboard
    before := DllCall("GetClipboardSequenceNumber", "uint")

    sample := "/test Привет ^+!#{}"
    DllCall("QueryPerformanceFrequency", "int64*", &frequency := 0)
    DllCall("QueryPerformanceCounter", "int64*", &start := 0)
    SendReplacement(sample "{rep}")
    DllCall("QueryPerformanceCounter", "int64*", &end := 0)
    elapsed := Round(1000 * (end - start) / frequency, 2)
    WaitForValue(field, sample)
    AssertClipboard(before, testClipboard)

    field.Value := ""
    longText := RepeatText("а", 159) "🎮" RepeatText(" длинный шаблон", 418)
    if !SendReplacement(longText)
        throw Error("The input test lost foreground focus during the long template")
    AssertClipboard(before, testClipboard)
    WaitForValue(field, longText)
    AssertClipboard(before, testClipboard)

    field.Value := ""
    SendReplacement("А{space}Б{!}{left 1}Y{enter}строка")
    WaitForValue(field, "А БY`nстрока!")
    AssertClipboard(before, testClipboard)

    field.Value := ""
    SendReplacement("Первая строка`r`nВторая строка")
    WaitForValue(field, "Первая строка`nВторая строка")
    Sleep(220)
    AssertClipboard(before, testClipboard)
    FileAppend("Windows input smoke passed. Short command handler: " elapsed "ms.`n", "*", "UTF-8")
} catch as err {
    FileAppend(err.Message "`n" err.Stack "`n", "**", "UTF-8")
    ExitApp(1)
} finally {
    if original && A_Clipboard = testClipboard
        A_Clipboard := original
}
ExitApp(0)

RepeatText(text, count) {
    value := ""
    Loop count
        value .= text
    return value
}
WaitForValue(field, expected) {
    deadline := A_TickCount + 5000
    while StrReplace(field.Value, "`r") != expected {
        if A_TickCount >= deadline
            throw Error("Unexpected text input. Expected " StrLen(expected) " UTF-16 units, got " StrLen(field.Value))
        Sleep(25)
    }
}
AssertClipboard(sequence, expected) {
    if A_Clipboard != expected || DllCall("GetClipboardSequenceNumber", "uint") != sequence
        throw Error("Trigger insertion modified the clipboard")
}
