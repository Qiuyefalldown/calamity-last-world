$ErrorActionPreference = 'Stop'
$taskRoot = $PSScriptRoot
$taskCandidates = Get-ChildItem -LiteralPath $taskRoot -Directory -Filter 'Godot*' | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Filter '*win64.exe' -File }
$taskEngine = $taskCandidates | Select-Object -First 1
if (-not $taskEngine) {
    $taskEngine = Get-ChildItem -LiteralPath (Join-Path $taskRoot 'tools/godot') -Filter '*win64.exe' -File | Select-Object -First 1
}
if (-not $taskEngine) { throw 'Godot executable not found in the project folder.' }
Start-Process -FilePath $taskEngine.FullName -ArgumentList @('--path', ('"' + (Join-Path $taskRoot 'game') + '"')) -WindowStyle Normal
