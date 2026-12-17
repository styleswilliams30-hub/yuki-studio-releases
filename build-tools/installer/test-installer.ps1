#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $RuntimeDir,
    [string] $WorkDir = (Join-Path $PSScriptRoot 'tools')
)
$ErrorActionPreference = 'Stop'
$runtime = (Get-Item -LiteralPath $RuntimeDir).FullName.TrimEnd('\')
$work = [IO.Path]::GetFullPath($WorkDir)
$id = 'test-' + [Guid]::NewGuid().ToString('N')
$result = Join-Path $work $id
$app = Join-Path $result 'Test installation'
$setup = Join-Path $result 'YukiStudio-Setup-TEST.exe'
$uninstaller = Join-Path $app 'Uninstall-YukiStudio.exe'
$sentinel = Join-Path $app 'assets\test-settings.txt'
$releaseRegistry = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\YukiStudio'
$hadEntry = Test-Path -LiteralPath $releaseRegistry
function Invoke-YukiInstallerTest([string] $Path, [int] $Expected = 0) {
    $proc = Start-Process -FilePath $Path -ArgumentList '/S' -WindowStyle Hidden -PassThru -Wait
    if ($proc.ExitCode -ne $Expected) { throw "$Path returned $($proc.ExitCode), expected $Expected." }
}

& "$PSScriptRoot\build-installer.ps1" -RuntimeDir $runtime -Destination $result -WorkDir $work -IsolatedTest | Out-Null
Invoke-YukiInstallerTest $setup
$files = @(Get-ChildItem -LiteralPath $runtime -Recurse -Force -File)
foreach ($file in $files) {
    $installed = $app + $file.FullName.Substring($runtime.Length)
    if ((Get-FileHash -LiteralPath $file.FullName).Hash -ne (Get-FileHash -LiteralPath $installed).Hash) {
        throw "Hash mismatch for $installed"
    }
}
$shell = New-Object -ComObject WScript.Shell
foreach ($shortcut in @('Test Desktop','Test Start')) {
    $link = $shell.CreateShortcut("$app\$shortcut\Yuki Studio.lnk")
    if ($link.TargetPath -ne "$app\YukiStudio.exe" -or $link.WorkingDirectory -ne $app) {
        throw "Incorrect shortcut in $shortcut"
    }
}
& "$PSScriptRoot\..\tests\bundled_runtime.ps1" -RuntimeDir $app -ScratchDir $work
Set-Content -LiteralPath $sentinel -Value 'Keep this file.'
$locked = [IO.File]::Open("$app\YukiStudio.exe", 'Open', 'Read', 'None')
try {
    Invoke-YukiInstallerTest $setup 14
}
finally {
    $locked.Dispose()
}
Invoke-YukiInstallerTest $setup
Invoke-YukiInstallerTest $uninstaller
$remaining = @(Get-ChildItem -LiteralPath $app -Recurse -File -Force)
if ($remaining.Length -ne 1 -or $remaining[0].FullName -ne $sentinel) {
    throw "Uninstall did not preserve only the user file in $app"
}
Invoke-YukiInstallerTest $setup 13
if ((Get-Content -LiteralPath $sentinel) -ne 'Keep this file.') { throw 'Test data changed.' }
if ((Test-Path -LiteralPath $releaseRegistry) -ne $hadEntry) { throw 'The real app registration changed.' }
Write-Output "PASS: $($files.Count) file hashes, both shortcuts, locked app check, upgrade, uninstall, retained data, occupied folder check."
# Keep failed test output for investigation. On success remove only the
# verified, unique working folder created by this invocation.
$resolved = (Resolve-Path -LiteralPath $result).Path
if ((Split-Path -Parent $resolved) -eq (Resolve-Path -LiteralPath $work).Path -and
    (Split-Path -Leaf $resolved) -eq $id) {
    Remove-Item -LiteralPath $resolved -Recurse -Force
}
