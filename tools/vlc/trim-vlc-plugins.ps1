# Deja en <BinDir>\plugins solo los plugins de VLC listados en vlc-plugins.txt.
# Lo llama Project.xml al terminar cada build de Windows; hxCodec vuelve a copiar el juego completo
# en cada build, así que el recorte se repite sin tocar la haxelib (que comparten otros proyectos).
param([Parameter(Mandatory = $true)][string]$BinDir)
$ErrorActionPreference = "Stop"

$plugins = Join-Path $BinDir "plugins"
if (-not (Test-Path $plugins)) { Write-Host "trim-vlc-plugins: no hay $plugins, nada que recortar"; exit 0 }
$plugins = (Resolve-Path $plugins).Path.TrimEnd("\")

$keep = @{}
foreach ($line in Get-Content (Join-Path $PSScriptRoot "vlc-plugins.txt")) {
    $l = $line.Trim()
    if ($l -eq "" -or $l.StartsWith("#")) { continue }
    $dir, $name = $l -split "/", 2
    $keep[("$dir\lib$($name)_plugin.dll").ToLowerInvariant()] = $true
}

$removed = 0; $kept = 0
foreach ($f in Get-ChildItem $plugins -Recurse -File) {
    $rel = $f.FullName.Substring($plugins.Length + 1).ToLowerInvariant()
    if ($keep.ContainsKey($rel)) { $kept++ } else { Remove-Item -LiteralPath $f.FullName -Force; $removed++ }
}
Get-ChildItem $plugins -Directory | Where-Object { -not (Get-ChildItem $_.FullName -Recurse -File) } | Remove-Item -Recurse -Force

$missing = $keep.Keys | Where-Object { -not (Test-Path (Join-Path $plugins $_)) }
foreach ($m in $missing) { Write-Host "trim-vlc-plugins: AVISO, falta $m" }
Write-Host "trim-vlc-plugins: $kept conservados, $removed quitados"
