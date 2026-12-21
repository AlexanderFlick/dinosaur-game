@echo off
rem Raptor Pack launcher. Double-click to play.
rem It finds Godot, prepares the project when it is new or updated, and starts the game.
rem The real work is the PowerShell script that follows the marker line.
title Raptor Pack
set "RAPTOR_LAUNCHER=%~f0"
powershell -NoProfile -Command "$s = Get-Content -LiteralPath $env:RAPTOR_LAUNCHER -Raw; Invoke-Expression $s.Substring($s.IndexOf('#' + 'POWERSHELL'))"
exit /b %ERRORLEVEL%
#POWERSHELL
# Where the game lives. Change this line if you move the folder.
$game = 'C:\code\dinosaur-game'

function Stop-WithMessage([string]$message) {
    Write-Host ''
    Write-Host $message -ForegroundColor Yellow
    Write-Host ''
    [void](Read-Host 'Press Enter to close')
    exit 1
}

if (-not (Test-Path -LiteralPath (Join-Path $game 'project.godot'))) {
    Stop-WithMessage "The game was not found at $game. If you moved it, open this file in Notepad and change the game folder on the line that starts with `$game."
}

# Find the Godot editor. A winget install sits in a folder named after the version,
# so look for the newest Godot .exe instead of relying on one fixed path.
$places = @()
if ($env:LOCALAPPDATA) { $places += Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages' }
if (${env:ProgramFiles(x86)}) { $places += Join-Path ${env:ProgramFiles(x86)} 'Steam\steamapps\common\Godot Engine' }
if ($env:ProgramFiles) { $places += Join-Path $env:ProgramFiles 'Godot' }
if ($env:USERPROFILE) { $places += Join-Path $env:USERPROFILE 'scoop\apps' }

$godot = $null
foreach ($place in $places) {
    if (-not (Test-Path -LiteralPath $place)) { continue }
    $exe = Get-ChildItem -LiteralPath $place -Recurse -File -Filter 'godot*.exe' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notmatch 'console' } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    if ($exe) {
        $godot = $exe.FullName
        break
    }
}
if (-not $godot) {
    foreach ($name in @('godot', 'godot_mono', 'godot4')) {
        $command = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command) {
            $godot = $command.Source
            break
        }
    }
}
if (-not $godot) {
    Stop-WithMessage 'Godot was not found on this computer. Install it with:  winget install GodotEngine.GodotEngine.Mono'
}

# The hunter's rifle is C#: build it when it is new or has changed (tools\build_gun.ps1,
# which comes with the game). Whatever happens there, the game still starts; it only
# means you play as a raptor until the rifle builds.
$buildScript = Join-Path $game 'tools\build_gun.ps1'
if (Test-Path -LiteralPath $buildScript) {
    try {
        & powershell -NoProfile -ExecutionPolicy Bypass -File $buildScript
        if ($LASTEXITCODE -ne 0) { Start-Sleep -Seconds 8 }
    } catch {
        Write-Host 'The rifle could not be built; starting without the hunter.' -ForegroundColor Yellow
        Start-Sleep -Seconds 8
    }
}

# A new or updated copy of the project has to be scanned by the editor once before it
# will run on its own. Do that when nothing has been prepared yet, or when any script,
# shader, scene or gun file is newer than the last time this launcher prepared it.
$marker = Join-Path $game '.godot\launcher_ready.txt'
$classes = Join-Path $game '.godot\global_script_class_cache.cfg'
$prepare = -not ((Test-Path -LiteralPath $marker) -and (Test-Path -LiteralPath $classes))
if (-not $prepare) {
    $since = (Get-Item -LiteralPath $marker).LastWriteTimeUtc
    $sources = @('scripts', 'shaders', 'scenes', 'gun') |
        ForEach-Object { Join-Path $game $_ } |
        Where-Object { Test-Path -LiteralPath $_ }
    $changed = $null
    if ($sources) {
        $changed = Get-ChildItem -LiteralPath $sources -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTimeUtc -gt $since } |
            Select-Object -First 1
    }
    if ($changed) { $prepare = $true }
}
if ($prepare) {
    Write-Host 'Getting the game ready. This happens the first time and after updates...'
    $import = Start-Process -FilePath $godot -ArgumentList "--headless --path `"$game`" --import" -PassThru -WindowStyle Hidden
    if (-not $import.WaitForExit(240000)) {
        try { $import.Kill() } catch { }
    }
    if (Test-Path -LiteralPath $classes) {
        Set-Content -LiteralPath $marker -Value 'Written by the Raptor Pack desktop launcher after it prepared the project.'
    } else {
        Stop-WithMessage 'Godot could not prepare the project. Open project.godot in Godot once, then try this launcher again.'
    }
}

Write-Host 'Starting Raptor Pack...'
Start-Process -FilePath $godot -ArgumentList "--path `"$game`""
