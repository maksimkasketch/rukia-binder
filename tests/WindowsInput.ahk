#Requires AutoHotkey v2.0
#Include ..\src\RukiaBinder.ahk

; Interactive smoke test. Use a disposable Windows session without other clipboard users.
original := ClipboardAll()
try {
    A_Clipboard := "original test clipboard"
    window := Gui(, "Rukia Binder input test")
    field := window.AddEdit("w520 r5")
    window.Show()
    WinWaitActive("ahk_id " window.Hwnd, , 2)
    field.Focus()

    sample := "Тест " RepeatText("длинный шаблон ", 35)
    DllCall("QueryPerformanceFrequency", "int64*", &frequency := 0)
    DllCall("QueryPerformanceCounter", "int64*", &start := 0)
    SendReplacement(sample "{rep}")
    DllCall("QueryPerformanceCounter", "int64*", &end := 0)
    elapsed := Round(1000 * (end - start) / frequency, 2)
    if elapsed >= 200
        throw Error("The insertion handler blocked for " elapsed "ms")
    Sleep(260)
    if field.Value != sample || A_Clipboard != "original test clipboard"
        throw Error("The long template or original clipboard was not restored")

    field.Value := ""
    SendReplacement("А{space}Б{!}{left 1}Y{enter}строка")
    Sleep(100)
    if StrReplace(field.Value, "`r") != "А БY`nстрока!"
        throw Error("Special-key order differs: " field.Value)

    field.Value := ""
    SendReplacement("Новый текст")
    Sleep(70)
    A_Clipboard := "new user clipboard"
    Sleep(200)
    if field.Value != "Новый текст" || A_Clipboard != "new user clipboard"
        throw Error("The clipboard restoration overwrote a newer copy")
    FileAppend("Windows input smoke passed. Long-template handler: " elapsed "ms.`n", "*", "UTF-8")
} catch as err {
    FileAppend(err.Message "`n" err.Stack "`n", "**", "UTF-8")
    ExitApp(1)
} finally {
    RestoreClipboard(true)
    A_Clipboard := original
}
ExitApp(0)

RepeatText(text, count) {
    value := ""
    Loop count
        value .= text
    return value
}
