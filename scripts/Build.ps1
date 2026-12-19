[CmdletBinding()]
param(
    [string] $Toolchain = (Join-Path ([System.IO.Path]::GetTempPath()) 'rukia-toolchain-v3.27'),
    [string] $OutputDirectory = (Join-Path $PSScriptRoot '../dist')
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$toolVersions = @(
    @{
        Directory = 'AutoHotkey'
        File = 'AutoHotkey64.exe'
        Url = 'https://github.com/AutoHotkey/AutoHotkey/releases/download/v2.0.19/AutoHotkey_2.0.19.zip'
        Sha = '4E0D0E65655066A646A210951320FEAEF0729A3597177131ADAEC4066BEF5869'
    }
    @{
        Directory = 'Ahk2Exe'
        File = 'Ahk2Exe.exe'
        Url = 'https://github.com/AutoHotkey/Ahk2Exe/releases/download/Ahk2Exe1.1.37.02a2/Ahk2Exe1.1.37.02a2.zip'
        Sha = 'C29B8C3A5124850D79FC9E66E2CA79677C377D7F31631AD3022BA159C5D9E3BE'
    }
)

New-Item -ItemType Directory -Force -Path $Toolchain, $OutputDirectory | Out-Null
foreach ($tool in $toolVersions) {
    $archive = Join-Path $Toolchain "$($tool.Directory).zip"
    if (!(Test-Path -LiteralPath $archive)) {
        Invoke-WebRequest -Uri $tool.Url -OutFile $archive
    }
    if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $tool.Sha) {
        throw "Unexpected SHA-256 for $archive. Remove the archive and retry."
    }
    # Always extract from the verified archive, including when restoring a CI cache.
    Expand-Archive -LiteralPath $archive -DestinationPath (Join-Path $Toolchain $tool.Directory) -Force
}

$base = (Resolve-Path (Join-Path $Toolchain 'AutoHotkey/AutoHotkey64.exe')).Path
$compiler = (Resolve-Path (Join-Path $Toolchain 'Ahk2Exe/Ahk2Exe.exe')).Path
$entrypoint = Join-Path $root 'src/RukiaBinder.ahk'
$test = Join-Path $root 'tests/Core.ahk'
$interpreter = Start-Process $base -ArgumentList "/ErrorStdOut /validate `"$entrypoint`"" -Wait -PassThru -NoNewWindow
if ($interpreter.ExitCode -ne 0) { throw 'AutoHotkey syntax validation failed.' }
$tests = Start-Process $base -ArgumentList "/ErrorStdOut `"$test`"" -Wait -PassThru -NoNewWindow
if ($tests.ExitCode -ne 0) { throw 'Core regression tests failed.' }

$output = Join-Path (Resolve-Path $OutputDirectory).Path 'RukiaBinder.exe'
if (Test-Path -LiteralPath $output) { Remove-Item -LiteralPath $output }
$arguments = "/in `"$entrypoint`" /out `"$output`" /base `"$base`" /compress 0 /silent verbose"
$build = Start-Process $compiler -ArgumentList $arguments -WorkingDirectory $root -Wait -PassThru -NoNewWindow
if ($build.ExitCode -ne 0 -or !(Test-Path -LiteralPath $output)) { throw 'Ahk2Exe compilation failed.' }
$version = (Get-Item -LiteralPath $output).VersionInfo.ProductVersion
if ($version -ne '3.29.0.0') { throw "Unexpected product version: $version" }
$hash = (Get-FileHash -LiteralPath $output -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  RukiaBinder.exe" | Set-Content -LiteralPath "$output.sha256" -Encoding ascii
Write-Output "Rukia Binder $version built at $output"
