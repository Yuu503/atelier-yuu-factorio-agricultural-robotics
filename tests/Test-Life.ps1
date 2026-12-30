# 稼働中のセーブと読み込み、版上げ、MOD の除去を画面なしで見る。手元だけ (127.0.0.1) のサーバーで保存する。
# -OldMods を指定すると、その写しの MOD で作ったセーブを今の MOD で読み直す。
param([switch]$NowOnly, [int]$Ticks = 7200, [string]$OldMods = (Join-Path $PSScriptRoot "old\agricultural-robotics"))
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$factorio = "C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\Factorio.exe"
if (Get-Process factorio -ErrorAction SilentlyContinue) { throw "Factorio が起動中です。" }
$run = Join-Path $PSScriptRoot "run-life"
if (Test-Path $run) { Get-ChildItem $run -Force | Remove-Item -Recurse -Force }
New-Item -ItemType Directory -Force $run | Out-Null
$test = Join-Path $PSScriptRoot "mods\agrobot-life-test"
$robotics = Join-Path $PSScriptRoot "..\mod"
$settings = Join-Path $run "server.json"
# 見本の設定を土台にして、外に出さない指定だけを書き換える。
$server = Get-Content (Join-Path $factorio "..\..\..\data\server-settings.example.json") -Raw | ConvertFrom-Json -AsHashtable
foreach ($pair in @{ name = "agrobot-life-test"; visibility = @{ public = $false; lan = $false }; require_user_verification = $false
    username = ""; password = ""; token = ""; game_password = ""; auto_pause = $false; autosave_interval = 0; non_blocking_saving = $false }.GetEnumerator()) {
    $server[$pair.Key] = $pair.Value
}
$server | ConvertTo-Json -Depth 4 | Set-Content $settings
$failed = @()

function New-Set([string]$label, [string[]]$sources) {
    $dir = Join-Path $run $label
    $mods = Join-Path $dir "mods"
    New-Item -ItemType Directory -Force $mods, (Join-Path $dir "write\saves") | Out-Null
    $names = @("base", "elevated-rails", "quality", "recycler", "space-age")
    foreach ($s in $sources) {
        $name = (Get-Content (Join-Path $s "info.json") -Raw | ConvertFrom-Json).name
        Copy-Item $s (Join-Path $mods $name) -Recurse; $names += $name
    }
    @{ mods = @($names | ForEach-Object { @{ name = $_; enabled = $true } }) } | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $mods "mod-list.json")
    "[path]`nread-data=__PATH__executable__/../../data`nwrite-data=$((Join-Path $dir 'write') -replace '\\','/')`n" | Set-Content (Join-Path $dir "config.ini")
    @{ dir = $dir; base = @("--config", (Join-Path $dir "config.ini"), "--mod-directory", $mods) }
}
function Invoke-Factorio($set, [string[]]$more) {
    $a = $set.base + $more
    $out = (& $factorio @a 2>&1 | Out-String) -split "`r?`n"
    if ($LASTEXITCODE -ne 0 -or @($out | Where-Object { $_ -match "^\s*[0-9.]+ Error |^Error |non-recoverable" }).Count) {
        $out | Select-Object -Last 30 | Write-Host; throw "Factorio の実行に失敗しました。"
    }
    $out
}
# サーバーで tick を進め、指定の行が出たら、自分が起動したサーバーだけを止める。
function Invoke-Server($set) {
    $map = Join-Path $set.dir "map.zip"
    Invoke-Factorio $set @("--create", $map) | Out-Null
    $log = Join-Path $set.dir "server.log"
    $port = Get-Random -Minimum 40000 -Maximum 60000
    $argument = ($set.base + @("--start-server", $map, "--server-settings", $settings, "--bind", "127.0.0.1", "--port", "$port") |
        ForEach-Object { "`"$_`"" }) -join " "
    $process = Start-Process $factorio -ArgumentList $argument -RedirectStandardOutput $log -PassThru -WindowStyle Hidden
    try {
        $deadline = (Get-Date).AddMinutes(8)
        while ($true) {
            Start-Sleep -Seconds 2
            $text = if (Test-Path $log) { Get-Content $log -Raw } else { "" }
            if ($text -match "STAT digest") { break }
            if ($process.HasExited -or (Get-Date) -gt $deadline -or $text -match "non-recoverable| Error ") {
                Get-Content $log -Tail 30 | Write-Host; throw "サーバーの実行に失敗しました。"
            }
        }
    } finally {
        if (-not $process.HasExited) { Stop-Process -Id $process.Id -Confirm:$false; $process.WaitForExit() }
    }
    $saved = Join-Path $set.dir "write\saves\mid.zip"
    if (-not (Test-Path $saved)) { throw "途中のセーブがありません。" }
    @{ save = $saved; lines = Get-Content $log }
}
function Show($lines) { $lines | Where-Object { $_ -match "TEST |STAT " } | ForEach-Object { $_ -replace '.*control.lua:\d+: ', '' } }
function Get-Digest($lines) { ($lines | Where-Object { $_ -match "STAT digest" } | Select-Object -First 1) -replace '.*(STAT digest)', '$1' }

"== 稼働中のセーブと読み込み (今の版)"
$now = New-Set "now" @($robotics, $test)
$result = Invoke-Server $now
Show $result.lines
$loaded = Invoke-Factorio $now @("--benchmark", $result.save, "--benchmark-ticks", "$Ticks", "--disable-audio")
Show $loaded
if ((Get-Digest $result.lines) -eq (Get-Digest $loaded) -and (Get-Digest $loaded)) { "TEST ok load-same-as-server" }
else { "TEST NG load-same-as-server"; $failed += "digest" }
if (@($loaded | Where-Object { $_ -match "TEST NG" }).Count -or -not @($loaded | Where-Object { $_ -match "TEST done" }).Count) { $failed += "scenario" }

if ($NowOnly) { return }
if (Test-Path $OldMods) {
"== 版上げ (前の版のセーブを今の版で読む)"
$old = New-Set "old" @((Resolve-Path $OldMods).Path, $test)
$result = Invoke-Server $old
$new = New-Set "upgraded" @($robotics, $test)
$out = Invoke-Factorio $new @("--benchmark", $result.save, "--benchmark-ticks", "$Ticks", "--disable-audio")
Show $out
if (@($out | Where-Object { $_ -match "TEST NG" }).Count -or -not @($out | Where-Object { $_ -match "TEST done" }).Count) { $failed += "upgrade" }
} else { "版上げは省きます (-OldMods がありません)。" }

"== MOD を外して読む"
$removed = New-Set "removed" @($test)
$out = Invoke-Factorio $removed @("--benchmark", $result.save, "--benchmark-ticks", "2800", "--disable-audio")
Show $out
if (-not @($out | Where-Object { $_ -match "TEST done" }).Count) { $failed += "remove" }

if ($failed) { throw "確認に失敗しました: $($failed -join ', ')" }
"全部通りました。"
