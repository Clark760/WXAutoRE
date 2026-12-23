param(
    [string]$GodotExe = "",
    [switch]$Windowed
)

# WXAutoRE 一键检查（设计文档 10.4）：
#   1. headless 导入项目
#   2. 核对 doc/mod数据格式.md 和注册表一致（tools/gen_mod_doc.gd --check）
#   3. 同时跑全部测试（tests/run_all.gd，含本体数据校验和 Mod 加载测试）和 B5 参考解（每关换 10 个种子，至少 8 次通关）
#   4. 跑 B1～B3 压测并对照阈值（tests/bench/run_bench.gd）；量的是耗时，所以单独跑
#   5. 加 -Windowed 时再跑界面走查（三个窗口，约 25 秒）、正式界面的帧间隔（约 15 秒）和窗口压测（约 90 秒），期间别动鼠标
# 用法：powershell -ExecutionPolicy Bypass -File tools\check.ps1 [-GodotExe 路径] [-Windowed]

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

function Find-Godot {
    param([string]$Manual)
    $candidates = @($Manual, $env:GODOT_EXE, "C:\Godot\Godot_console.exe", "C:\Godot\godot_console.exe")
    foreach ($c in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($c) -and (Test-Path -LiteralPath $c)) { return $c }
    }
    $cmd = Get-Command godot_console -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    throw "找不到 Godot。请用 -GodotExe 指定，或设置环境变量 GODOT_EXE。"
}

function Invoke-Step {
    param([string]$Name, [string[]]$GodotArgs)
    Write-Host "[检查] $Name"
    & $script:godot @GodotArgs
    if ($LASTEXITCODE -ne 0) { throw "$Name 未通过（退出码 $LASTEXITCODE）" }
}

# 互不相干的几项同时跑，全部跑完再按顺序打印，有一项不过就失败
function Invoke-Together {
    param([System.Collections.Specialized.OrderedDictionary]$Steps)
    $jobs = @()
    foreach ($name in $Steps.Keys) {
        $out = [System.IO.Path]::GetTempFileName()
        $err = [System.IO.Path]::GetTempFileName()
        $line = ($Steps[$name] | ForEach-Object { '"{0}"' -f $_ }) -join " "
        $p = Start-Process -FilePath $script:godot -ArgumentList $line -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
        $null = $p.Handle  # 不先取一次句柄，进程结束后就拿不到退出码
        $jobs += [pscustomobject]@{ Name = $name; Process = $p; Out = $out; Err = $err }
    }
    $failed = @()
    foreach ($j in $jobs) {
        $j.Process.WaitForExit()
        Write-Host "[检查] $($j.Name)"
        Get-Content -LiteralPath $j.Out, $j.Err -Encoding UTF8 | Where-Object { $_ -ne "" -and $_ -notlike "Godot Engine*" } | ForEach-Object { Write-Host $_ }
        if ($j.Process.ExitCode -ne 0) { $failed += "$($j.Name)（退出码 $($j.Process.ExitCode)）" }
        Remove-Item -LiteralPath $j.Out, $j.Err
    }
    if ($failed.Count -gt 0) { throw "未通过：$($failed -join '、')" }
}

$script:godot = Find-Godot $GodotExe
Write-Host "[检查] Godot：$script:godot"

Invoke-Step "导入项目" @("--headless", "--path", $root, "--import")
Invoke-Step "数据格式文档是最新的" @("--headless", "--path", $root, "--script", "res://tools/gen_mod_doc.gd", "--", "--check")
$steps = [ordered]@{ "全部测试" = @("--headless", "--path", $root, "--script", "res://tests/run_all.gd") }
foreach ($stages in @(@("stage_01", "stage_02", "stage_03"), @("stage_04"), @("stage_05"), @("stage_06"))) {
    $steps["B5 参考解 $($stages -join ' ')"] = @("--headless", "--path", $root, "--script", "res://tests/bench/run_reference.gd", "--") + $stages
}
Invoke-Together $steps
Invoke-Step "压测 B1～B3" @("--headless", "--path", $root, "--script", "res://tests/bench/run_bench.gd", "--", "B1", "B2", "B3")
if ($Windowed) {
    $shots = Join-Path ([System.IO.Path]::GetTempPath()) "wxautore-tour"
    Invoke-Together ([ordered]@{
        "界面走查：操作" = @("--path", $root, "--", "--tour=$shots", "--part=1")
        "界面走查：打到通关" = @("--path", $root, "--", "--tour=$shots", "--part=2")
        "界面走查：框选和编组" = @("--path", $root, "--", "--tour=$shots", "--part=3")
    })
    Invoke-Step "正式界面的帧间隔" @("--path", $root, "--", "--tour=$shots", "--part=4")
    Write-Host "[检查] 走查截图在 $shots"
    Invoke-Step "窗口压测 B2" @("--path", $root, "--", "--scenario=B2", "--bench")
}

Write-Host "[检查] 全部通过"
