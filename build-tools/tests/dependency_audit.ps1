#requires -Version 5.1
<#
.SYNOPSIS
Check all PE imports in the Windows x64 Yuki Studio package without starting it.
.DESCRIPTION
Run from 64-bit PowerShell on a developer PC with MSVC. Scans every staged EXE
and DLL including dynamic plugins, delay imports and the optional camera filter.
Only the fixed Windows import list below may resolve outside the package. The
developer's PATH, installed OBS, SDKs and machine-wide redistributables do not
satisfy any third-party import. Use bundled_runtime.ps1 as the separate live test.
This check does not emulate Win32 loading, parse compressed installers or verify
API-set versions, GPU drivers, camera registration or dynamically selected DLLs.
.EXAMPLE
.\tests\dependency_audit.ps1 -RuntimeDir '.\build\app'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RuntimeDir,
    [string]$Dumpbin
)
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT' -or -not [Environment]::Is64BitProcess) {
    throw 'Use 64-bit PowerShell on Windows.'
}
$runtime = (Get-Item -LiteralPath $RuntimeDir).FullName.TrimEnd('\')
$bin = Join-Path $runtime 'engine\bin\64bit'
if (-not $Dumpbin) {
    $vs = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio'
    $where = Join-Path $vs 'Installer\vswhere.exe'
    if (Test-Path -LiteralPath $where) {
        $Dumpbin = & $where -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -find 'VC\Tools\MSVC\*\bin\Hostx64\x64\dumpbin.exe' |
            Sort-Object -Descending | Select-Object -First 1
    }
    if (-not $Dumpbin) {
        $Dumpbin = Get-ChildItem "$vs\*\BuildTools\VC\Tools\MSVC\*\bin\Hostx64\x64\dumpbin.exe" -File |
            Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
    }
}
if (-not $Dumpbin -or -not (Test-Path -LiteralPath $Dumpbin -PathType Leaf)) {
    throw 'MSVC x64 dumpbin.exe was not found. Supply its absolute path using -Dumpbin.'
}

# Never trust a runtime's executables or DLLs as compiler tools.
$tool = (Resolve-Path -LiteralPath $Dumpbin).Path
if ($tool.StartsWith("$runtime\", [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Use the MSVC installation outside the runtime for dumpbin.'
}
$windows = @'
advapi32 authz avicap32 avrt bcrypt comctl32 comdlg32 coremessaging crypt32
d3d11 d3d12 d3d9 d3dcompiler_47 dnsapi dwmapi dwrite dxgi gdi32 gdiplus hid
icuuc imm32 psapi iphlpapi kernel32 mfplat mfreadwrite mmdevapi mpr ncrypt netapi32 ntdll
ole32 oleaut32 pdh rpcrt4 secur32 setupapi shell32 shlwapi uiautomationcore user32
userenv uxtheme version winhttp winmm wldap32 ws2_32 wtsapi32
'@ -split '\s+'
$required = @(
    'YukiStudio.exe','sqldrivers\qsqlite.dll','platforms\qwindows.dll','imageformats\qico.dll',
    'imageformats\qjpeg.dll','imageformats\qgif.dll','tls\qschannelbackend.dll'
)
# An entire missing plugin has no imports to inspect. Assert the manifest
# separately so removal of a late-loaded module cannot silently reduce coverage.
foreach ($line in Get-Content -LiteralPath "$PSScriptRoot\..\scripts\engine-files.sha256") {
    if ($line -match '^[0-9a-f]{64}  (.+\.(dll|exe))$') {
        $path = $Matches[1].Replace('/','\')
        if ($path -eq 'bin\64bit\Qt6Svg.dll') { $required += 'Qt6Svg.dll'; continue }
        $required += "engine\$path"
        if ($path -match '^bin\\64bit\\(obs-[\w-]+\.exe)$') { $required += $Matches[1] }
    }
}
$records = @{}
$issues = [Collections.Generic.List[string]]::new()
$imports = 0
$delays = 0
$foundObs = $false
# Read one PE at a time so long, localized or wrapped output file names do not
# affect import attribution. The dumpbin process only reads the staged files.
$items = Get-ChildItem -LiteralPath $runtime -Recurse -File -Force |
    Where-Object { $_.Extension -in '.exe','.dll' }
foreach ($item in $items) {
    $relative = $item.FullName.Substring($runtime.Length + 1)
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Unexpected link $relative" }
    $is32 = $relative -match '^engine\\core\\win-capture\\data\\(get-graphics-offsets32\.exe|graphics-hook32\.dll|inject-helper32\.exe)$' -or
        $relative -eq 'Optional\YukiCamera-Setup.exe'
    $machine = if ($is32) { '14C' } else { '8664' }
    $headers = & $tool /NOLOGO /HEADERS /DEPENDENTS $item.FullName
    if ($LASTEXITCODE -ne 0) { throw "Cannot inspect $relative" }
    if (-not ($headers -match "^\s*$machine\s+machine\s+")) {
        $issues.Add("$relative has unexpected machine type. Expected $machine.")
    }
    $dlls = @($headers | Where-Object { $_ -match '^\s+[\w.-]+\.dll\s*$' } |
        ForEach-Object { $_.Trim() })
    if (-not $dlls.Count) { $issues.Add("No imports decoded for $relative") }
    $records[$item.FullName] = $machine
    if ($relative -eq 'YukiStudio.exe') {
        $foundObs = ($headers -join ' ') -match 'delay load dependencies:\s+obs\.dll\b'
    }
    if ($headers -match 'delay load dependencies:') { $delays++ }
    $sys = if ($is32) { 'SysWOW64' } else { 'System32' }
    foreach ($dll in $dlls) {
        $imports++
        if ($dll -match '^(api|ext)-ms-win-[\w-]+\.dll$') { continue }
        if ([IO.Path]::GetFileNameWithoutExtension($dll) -in $windows) {
            if (-not [IO.File]::Exists("$env:SystemRoot\$sys\$dll")) {
                $issues.Add("$relative requires Windows component $sys\$dll on this host")
            }
            continue
        }
        # The application must start before Engine::start selects private paths.
        # The explicitly loaded Qt image plugin and engine plugins run later.
        $dirs = @($runtime)
        if ($relative -match '^voice-en-us\\(libvosk|libgcc_s_seh-1|libstdc\+\+-6|libwinpthread-1)\.dll$') {
            # Only the four pinned MinGW binaries import the operating system's legacy CRT.
            $dirs = if ($dll -eq 'msvcrt.dll') { @("$env:SystemRoot\System32") }
                    else { @(Join-Path $runtime 'voice-en-us') }
        } elseif ($is32 -or $item.Name -eq 'obs-virtualcam-module64.dll') {
            $dirs = @() # Standalone camera and x86 helpers require only Windows.
        } elseif ($relative.StartsWith('inference\', [StringComparison]::OrdinalIgnoreCase)) {
            $dirs = @((Join-Path $runtime 'inference'), $runtime)
        } elseif ($relative -eq 'YukiStudio.exe' -and $dll -eq 'obs.dll') {
            $dirs = @($bin)
        } elseif ($relative.StartsWith('engine\', [StringComparison]::OrdinalIgnoreCase) -or
                  $item.Name -match '^obs-.*\.exe$') {
            # The engine supplies both folders on its private child-process PATH.
            $dirs = @($bin, $runtime)
        }
        $resolved = $false
        foreach ($dir in $dirs) {
            if ([IO.File]::Exists("$dir\$dll")) { $resolved = $true; break }
        }
        if (-not $resolved) { $issues.Add("$relative requires missing or unapproved import $dll") }
    }
}
foreach ($path in $required) {
    if (-not $records.ContainsKey("$runtime\$path")) { $issues.Add("Missing $path") }
}
if (-not $foundObs) { $issues.Add('The desktop executable must delay-load obs.dll.') }
if ($issues.Count) { throw ($issues -join [Environment]::NewLine) }
Write-Output "PASS $($records.Count) PE files, $imports imports, delay-import table count $delays. All non-system imports resolved inside Yuki Studio."
