#Requires AutoHotkey v2.0
#Include ..\src\RukiaBinder.ahk

try {
    repo := "maksimkasketch/rukia-binder"
    tag := "v3.27"
    digest := "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    url := "https://github.com/" repo "/releases/download/" tag "/RukiaBinder.exe"
    metadata := '{"tag_name":"v3.27","assets":[{"browser_download_url":"' url
        . '","state":"uploaded","size":4934656,"name":"RukiaBinder.exe","digest":"sha256:' digest '"}]}'
    release := JSON.parse(metadata)
    asset := ReleaseAsset(release, repo, tag)
    Assert(asset && asset.url = url && asset.sha = digest && asset.size = 4934656, "Release metadata")
    release["assets"][1]["digest"] := ""
    Assert(!ReleaseAsset(release, repo, tag), "Missing digest")
    release["assets"][1]["digest"] := "sha256:" digest
    Assert(!ReleaseAsset(release, repo, "v3.28"), "URL must match the release tag")
    release28 := Map("tag_name", "v3.28", "assets", [Map("name", "RukiaBinder.exe", "state", "uploaded", "size", 4934656,
        "browser_download_url", "https://github.com/" repo "/releases/download/v3.28/RukiaBinder.exe", "digest", "sha256:" digest)])
    feed := [Map("tag_name", "v4.0", "prerelease", true), release, Map("tag_name", "v5.0", "draft", true), release28]
    candidate := UpdateCandidate(feed, repo, "3.27")
    Assert(candidate.state = "available" && candidate.version = "3.28", "Select the highest published stable version")
    Assert(UpdateCandidate(feed, repo, "3.28").state = "current", "Do not offer an installed release")
    release28["assets"][1]["digest"] := ""
    Assert(UpdateCandidate(feed, repo, "3.27").state = "waiting", "Wait for the digest of the new release")
    Assert(UpdateRetryDelay(1) = 15000 && UpdateRetryDelay(2) = 30000 && UpdateRetryDelay(8) = 300000, "Back off after network failure")
    Assert(UpdateRetryDelay(1, 429) = 60000, "Slow down after GitHub rate limiting")
    Assert(UpdateServerDelay("18", "0", "1200", "", 1000) = 201000, "Respect GitHub rate-limit reset")
    Assert(UpdateServerDelay("18", "12", "1200", "25", 1000) = 25000, "Respect the longest server delay")
    release["assets"][1]["browser_download_url"] := "http://example.test/RukiaBinder.exe"
    Assert(!ReleaseAsset(release, repo, tag), "Unexpected download origin")

    Assert(WebCommand('{"text":"saveTrigger","cmd":"copyText"}') = "copyText", "Command field")
    Assert(WebCommand('{"text":{"cmd":"restartBinder"}}') = "", "Nested command field")
    Assert(BinderPage("https://binder.local/ui/index.html?v=3.27", "index"), "Local UI")
    Assert(!BinderPage("https://binder.local.example/ui/index.html", "index"), "Unrelated origin")
    Assert(JsonStringField('{"text":"строка\nвторая \\n"}', "text") = "строка`nвторая \n", "Clipboard line breaks")

    folder := A_Temp "\rukia-core-test-" DllCall("GetCurrentProcessId", "uint")
    DirCreate(folder)
    try {
        exe := folder "\RukiaBinder.exe"
        temp := exe ".download"
        backup := exe ".old"
        Assert(WriteTextFile(exe, "MZ-old", "UTF-8-RAW"), "Write original")
        Assert(WriteTextFile(temp, "MZ-new", "UTF-8-RAW"), "Write update")
        hash := FileSha256(temp)
        Assert(ValidateUpdateFile(temp, 6, hash), "Valid PE header and digest")
        Assert(!ValidateUpdateFile(temp, 5, hash), "Incorrect download size")
        Assert(!ValidateUpdateFile(temp, 6, digest), "Incorrect digest")
        Assert(!ReplaceAndLaunchUpdate(exe, temp, backup, FailLaunch), "Failed launch returned an error")
        Assert(FileRead(exe, "UTF-8") = "MZ-old" && !FileExist(backup), "Restored executable")
        Assert(WriteTextFile(temp, "MZ-new", "UTF-8-RAW"), "Retry update")
        Assert(ReplaceAndLaunchUpdate(exe, temp, backup, (*) => 0), "Successful replacement")
        Assert(FileRead(exe, "UTF-8") = "MZ-new" && FileRead(backup, "UTF-8") = "MZ-old", "Backup survives until startup")
    } finally DirDelete(folder, true)
    FileAppend("Core regression tests passed.`n", "*", "UTF-8")
    ExitApp(0)
} catch as err {
    FileAppend(err.Message "`n" err.Stack "`n", "**", "UTF-8")
    ExitApp(1)
}

Assert(ok, message) {
    if !ok
        throw Error(message)
}
FailLaunch(*) {
    throw Error("Simulated launch failure")
}
