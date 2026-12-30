# 画面なしで、別の MOD が作物と建物を足した場合を確かめる (PowerShell 7)。
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$factorio = "C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\Factorio.exe"
if (Get-Process factorio -ErrorAction SilentlyContinue) { throw "Factorio が起動中です。" }
$run = Join-Path $PSScriptRoot "run-ext"
$mods = Join-Path $run "mods"
if (Test-Path $run) { Get-ChildItem $run -Force | Remove-Item -Recurse -Force }
New-Item -ItemType Directory -Force $mods, (Join-Path $run "write") | Out-Null
Copy-Item (Join-Path $PSScriptRoot "..\mod") (Join-Path $mods "agricultural-robotics") -Recurse
foreach ($name in "agrobot-ext-test") { Copy-Item (Join-Path $PSScriptRoot "mods\$name") $mods -Recurse }
$names = "base", "elevated-rails", "quality", "recycler", "space-age", "agricultural-robotics", "agrobot-ext-test"
@{ mods = @($names | ForEach-Object { @{ name = $_; enabled = $true } }) } | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $mods "mod-list.json")
$config = Join-Path $run "config.ini"
"[path]`nread-data=__PATH__executable__/../../data`nwrite-data=$((Join-Path $run 'write') -replace '\\','/')`n" | Set-Content $config
$save = Join-Path $run "s.zip"
$out = (& $factorio --config $config --mod-directory $mods --create $save 2>&1 | Out-String) -split "`r?`n"
if (-not (Test-Path $save)) { $out | Select-Object -Last 30; throw "地図の作成に失敗しました。" }
$out = (& $factorio --config $config --mod-directory $mods --benchmark $save --benchmark-ticks 28300 --disable-audio 2>&1 | Out-String) -split "`r?`n"
$out | Where-Object { $_ -match "TEST| Error|^Error|stack traceback|^\s+(control|\[C\]|\.\.\.|__)" } | ForEach-Object { $_ -replace '.*control.lua:\d+: (TEST)', '$1' }
if (@($out | Where-Object { $_ -match "TEST NG" }).Count -or -not @($out | Where-Object { $_ -match "TEST done" }).Count) { throw "確認に失敗しました。" }
