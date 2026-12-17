#requires -Version 5.1
<#
.SYNOPSIS
Check an extracted or installed x64 Yuki Studio runtime in place.
.DESCRIPTION
Only the test process receives the private environment. The installed OBS tree
and the Yuki profile are never moved, renamed, or read as test fixtures.
The parent YukiStudio.exe's loaded DLLs are sampled during its generated media
self-test. A clean Windows VM is still required to rule out system dependencies.
Logs, module evidence, a recording and the negative fixture stay in ScratchDir.
.EXAMPLE
.\tests\bundled_runtime.ps1 -RuntimeDir '.\build\app' -ScratchDir '.\build'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RuntimeDir,
    [Parameter(Mandatory)][string]$ScratchDir,
    [switch]$SkipNegative,
    [ValidateRange(30,900)][int]$TimeoutSeconds = 150
)
$ErrorActionPreference = 'Stop'
if (-not [Environment]::Is64BitProcess -or $env:OS -ne 'Windows_NT') {
    throw 'Use 64-bit Windows PowerShell or 64-bit PowerShell on Windows.'
}
$runtime = (Get-Item -LiteralPath $RuntimeDir).FullName.TrimEnd('\')
$engine = Join-Path $runtime 'engine'
$bin = Join-Path $engine 'bin\64bit'
$core = Join-Path $engine 'core'
$plugins = @(
    'image-source','obs-text','obs-ffmpeg','obs-outputs','obs-x264','obs-nvenc','obs-qsv11',
    'rtmp-services','win-capture','win-dshow','win-wasapi','obs-filters','obs-transitions'
)
# These two adapter-specific modules are required on disk. Their initializers
# can decline to load when a compatible GPU or driver isn't available.
$optional = @('obs-nvenc.dll','obs-qsv11.dll')
$expected = @{}
function Add-YukiRuntimeFile([string]$File) {
    $item = Get-Item -LiteralPath $File
    if ($item.PSIsContainer -or $item.Length -eq 0 -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a local, nonempty runtime file at $File"
    }
    $expected[$item.Name] = $item.FullName
}
foreach ($name in @('YukiStudio.exe','Qt6Core.dll','Qt6Gui.dll','Qt6Widgets.dll','Qt6Network.dll','platforms\qwindows.dll',
                    'Qt6Svg.dll','engine\bin\64bit\imageformats\qsvg.dll','msvcp140.dll','vcruntime140.dll')) {
    Add-YukiRuntimeFile (Join-Path $runtime $name)
}
foreach ($name in @('obs.dll','libobs-d3d11.dll','w32-pthreads.dll')) {
    Add-YukiRuntimeFile (Join-Path $bin $name)
}
foreach ($prefix in @('avcodec','avformat','avutil','swscale','swresample','libx264')) {
    $files = @(Get-ChildItem -LiteralPath $bin -File -Filter "$prefix-*.dll")
    if ($files.Count -ne 1) { throw "Expected one version of $prefix in $bin" }
    Add-YukiRuntimeFile $files[0].FullName
}
foreach ($name in $plugins) {
    Add-YukiRuntimeFile (Join-Path $core "$name\$name.dll")
}
foreach ($item in Get-ChildItem -LiteralPath $core -Directory -Force) {
    if ($item.Name -notin $plugins) { throw "Unexpected core module folder $($item.FullName)" }
}
foreach ($relative in @('engine','engine\bin','engine\bin\64bit','engine\core','engine\data','engine\data\libobs') +
                      @($plugins | ForEach-Object { "engine\core\$_" })) {
    $item = Get-Item -LiteralPath (Join-Path $runtime $relative)
    if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Unexpected or linked runtime directory $($item.FullName)"
    }
}
if (-not (Test-Path -LiteralPath "$engine\data\libobs\default.effect" -PathType Leaf)) {
    throw 'Missing bundled libobs shader data.'
}
Write-Output "PASS bundled engine layout and all $($plugins.Count) allowlisted core modules on disk."

$scratch = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ScratchDir)
$work = Join-Path $scratch ('runtime-check-' + [Guid]::NewGuid().ToString('N'))
if ($work.StartsWith($runtime + '\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Choose scratch storage outside the runtime folder to keep the installation unchanged.'
}
[void][IO.Directory]::CreateDirectory($work)
Write-Output "Isolated evidence folder $work"

function Invoke-YukiBundleProbe([string]$AppDir, [string]$Name, [bool]$Negative) {
    $caseDir = Join-Path $work $Name
    $profileDir = Join-Path $caseDir 'profile'
    $stage = Join-Path $caseDir 'test'
    $fakeProgramFiles = Join-Path $caseDir 'Empty Program Files'
    foreach ($dir in @($profileDir,$fakeProgramFiles,"$profileDir\Local","$profileDir\Roaming","$profileDir\Temp")) {
        [void][IO.Directory]::CreateDirectory($dir)
    }
    $launch = New-Object Diagnostics.ProcessStartInfo
    $launch.FileName = Join-Path $AppDir 'YukiStudio.exe'
    $launch.Arguments = '--self-test "' + $stage + '"'
    $launch.WorkingDirectory = $caseDir
    $launch.UseShellExecute = $false
    $launch.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
    $launch.CreateNoWindow = $true
    $launch.RedirectStandardOutput = $true
    $launch.RedirectStandardError = $true
    $vars = $launch.EnvironmentVariables
    foreach ($key in @($vars.Keys)) {
        if ($key -match '^(OBS_|QT_|QML|FFREPORT$)') { $vars.Remove($key) }
    }
    $vars['ProgramW6432'] = $fakeProgramFiles
    $vars['ProgramFiles'] = $fakeProgramFiles
    $vars['ProgramFiles(x86)'] = $fakeProgramFiles
    $vars['PATH'] = [Environment]::SystemDirectory + ';' + $env:SystemRoot
    $vars['USERPROFILE'] = $profileDir
    $vars['LOCALAPPDATA'] = "$profileDir\Local"
    $vars['APPDATA'] = "$profileDir\Roaming"
    $vars['TEMP'] = "$profileDir\Temp"
    $vars['TMP'] = "$profileDir\Temp"

    $seen = @{}
    $samples = 0
    $lastError = ''
    $process = [Diagnostics.Process]::Start($launch)
    $childId = $process.Id
    try {
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while (-not $process.HasExited) {
            if ($clock.Elapsed.TotalSeconds -gt $TimeoutSeconds) {
                # Terminate only the specific disposable child created above.
                if (-not $process.HasExited) { $process.Kill() }
                throw "$Name exceeded $TimeoutSeconds seconds. Inspect $caseDir"
            }
            try {
                $snapshot = Get-Process -Id $childId -ErrorAction Stop
                try {
                    foreach ($module in $snapshot.Modules) {
                        $path = $module.FileName
                        if ($path) { $seen[$path] = $module.ModuleName }
                    }
                    $samples++
                } finally { $snapshot.Dispose() }
            } catch {
                # A module list can change during startup or disappear on exit.
                $lastError = $_.Exception.Message
            }
            if ($process.WaitForExit(200)) { break }
        }
        $code = $process.ExitCode
        foreach ($capture in @(@('stdout',$stdout),@('stderr',$stderr))) {
            if ($capture[1].Wait(3000)) {
                [IO.File]::WriteAllText("$caseDir\$($capture[0]).txt",$capture[1].Result)
            }
        }
    } finally { $process.Dispose() }

    $observed = @{}
    $violations = @()
    foreach ($path in $seen.Keys) {
        $file = $seen[$path]
        $inside = $path.StartsWith($AppDir + '\',[StringComparison]::OrdinalIgnoreCase)
        if ($expected.ContainsKey($file)) {
            $want = $expected[$file]
            if ($Negative -and -not $want.StartsWith($engine + '\',[StringComparison]::OrdinalIgnoreCase)) {
                $want = $AppDir + $want.Substring($runtime.Length)
            }
            if ($path -ne $want -or -not $inside) { $violations += $path }
            $observed[$file] = $path
        } elseif (-not $inside -and ($path -match '\\obs-studio\\' -or
            $file -match '^(obs[-.]|libobs[-.]|av(codec|device|filter|format|util)-|sw(scale|resample)-|libx264-|Qt6)')) {
            $violations += $path
        } elseif ($inside) {
            $observed[$file] = $path
        }
    }
    @("PID $childId  Samples $samples  Exit $code") + @($observed.Values | Sort-Object) + $violations |
        Set-Content -LiteralPath "$caseDir\modules.txt" -Encoding UTF8
    if ($violations.Count) { throw "Unexpected DLL origin during $Name probe: $($violations -join ', ')" }
    $result = Join-Path $stage 'results.txt'
    if (-not (Test-Path -LiteralPath $result -PathType Leaf)) {
        throw "$Name exited $code before writing a self-test log. Inspect $caseDir"
    }
    $lines = Get-Content -LiteralPath $result -Encoding UTF8
    if ($Negative) {
        if ($code -ne 5 -or -not ($lines -match '^FAIL .*(engine|obs\.dll|runtime)') -or
            ($lines -match '^Engine initialized') -or $observed.ContainsKey('obs.dll')) {
            throw "Expected controlled missing-engine failure. Inspect $caseDir"
        }
        Write-Output "PASS missing engine reported at startup with exit 5. No installed fallback observed."
        return
    }
    if ($code -ne 0 -or ($lines -match '^FAIL ') -or -not ($lines -match '^Exit 0$') -or
        -not ($lines -match '^Engine initialized$') -or -not ($lines -match '^PASS reopen and play saved MKV')) {
        throw "Self-test failed with exit $code. Inspect $result"
    }
    $missing = @($expected.Keys | Where-Object { $_ -notin $optional -and -not $observed.ContainsKey($_) })
    if ($missing.Count) {
        throw "Required modules not observed after $samples samples: $($missing -join ', '). $lastError"
    }
    foreach ($file in $optional) {
        if (-not $observed.ContainsKey($file)) { Write-Output "Optional GPU module not observed: $file" }
    }
    $passes = @($lines -match '^PASS ').Count
    Write-Output "PASS $passes desktop checks, $samples samples, $($observed.Count) app modules, no external OBS DLLs observed."
    Write-Output "Module paths in $caseDir\modules.txt"
}

Invoke-YukiBundleProbe $runtime 'bundled' $false
if (-not $SkipNegative) {
    # Build a separate, incomplete copy. Never hide or rename live engine files.
    $fixture = Join-Path $work 'Missing engine fixture'
    [void][IO.Directory]::CreateDirectory("$fixture\platforms")
    [void][IO.Directory]::CreateDirectory("$fixture\assets")
    foreach ($file in Get-ChildItem -LiteralPath $runtime -File) {
        if ($file.Name -match '^(YukiStudio\.exe|qt\.conf|(Qt6|msvcp|vcruntime|concrt)[\w.-]+\.dll)$') {
            Copy-Item -LiteralPath $file.FullName -Destination $fixture
        }
    }
    Copy-Item -LiteralPath "$runtime\platforms\qwindows.dll" -Destination "$fixture\platforms"
    Copy-Item -LiteralPath "$runtime\assets\mark.png" -Destination "$fixture\assets"
    Invoke-YukiBundleProbe $fixture 'missing' $true
}
