# Builds the game's C# (the hunter's rifle, under gun/) when it is new or has changed. The raptor game does not need
# it: if this fails, the game still plays and only the hunter is switched off. The desktop launcher runs this before it
# starts the game; run it by hand after changing any .cs file:
#
#   powershell -ExecutionPolicy Bypass -File tools\build_gun.ps1 [-Force]
#
# Exit code 0: built, or nothing to do. 1: the build failed. 2: no .NET SDK.
# Written for Windows PowerShell 5.1 (what "powershell" is on Windows), so no newer syntax.
param([switch]$Force)
$game = Split-Path -Parent $PSScriptRoot
$project = Join-Path $game 'RaptorPack.csproj'
$built = Join-Path $game '.godot\mono\temp\bin\Debug\RaptorPack.dll'
if (-not (Test-Path -LiteralPath $project)) { exit 0 }

$stale = $Force.IsPresent -or (-not (Test-Path -LiteralPath $built))
if (-not $stale) {
    $since = (Get-Item -LiteralPath $built).LastWriteTimeUtc
    $newer = Get-ChildItem -LiteralPath (Join-Path $game 'gun') -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { ($_.Extension -eq '.cs' -or $_.Extension -eq '.csproj') -and ($_.FullName -notmatch '\\(bin|obj)\\') -and ($_.LastWriteTimeUtc -gt $since) } |
        Select-Object -First 1
    if ($newer -or ((Get-Item -LiteralPath $project).LastWriteTimeUtc -gt $since)) { $stale = $true }
}
if (-not $stale) { exit 0 }

if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
    Write-Host 'The .NET SDK (dotnet) was not found, so the hunter is switched off. Install it with:  winget install Microsoft.DotNet.SDK.8' -ForegroundColor Yellow
    exit 2
}
Write-Host "Building the rifle's code (the hunter)..."
& dotnet build $project --nologo -v q
if ($LASTEXITCODE -ne 0) {
    Write-Host "The rifle's code did not build (the messages above say why), so the hunter is switched off. The raptor game still plays." -ForegroundColor Yellow
    exit 1
}
exit 0
