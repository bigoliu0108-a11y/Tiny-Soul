param(
    [string]$GodotExe = ""
)

$ErrorActionPreference = "Continue"
$ProjectRoot = Split-Path -Parent $PSScriptRoot

if ([string]::IsNullOrWhiteSpace($GodotExe)) {
    $candidates = @(
        "C:\Users\User\Downloads\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64_console.exe",
        "C:\Users\User\Downloads\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64.exe"
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) {
            $GodotExe = $c
            break
        }
    }
    if ([string]::IsNullOrWhiteSpace($GodotExe)) {
        $cmd = Get-Command godot -ErrorAction SilentlyContinue
        if ($cmd) { $GodotExe = $cmd.Source }
    }
}

if ([string]::IsNullOrWhiteSpace($GodotExe) -or -not (Test-Path $GodotExe)) {
    Write-Error "找不到 Godot 4.3 執行檔，請以 -GodotExe 參數指定 Godot 4.3 路徑。"
    exit 2
}

Write-Host "=== Tiny Soul 一鍵回歸驗證 (Godot 4.3) ===" -ForegroundColor Cyan
Write-Host "Godot: $GodotExe"
Write-Host "Project: $ProjectRoot"
Write-Host ""

$checks = @(
    @{ Name = "1. 主角動畫紅線檢查 (check_hero_anims.gd)"; Script = "res://tools/check_hero_anims.gd" },
    @{ Name = "2. 競技場擺放與物理驗證 (arena_validator.gd)"; Script = "res://docs/tools/arena_validator.gd" },
    @{ Name = "3. WL-1/WL-2 數值動態讀取與基建檢查 (check_balance_dynamic.gd)"; Script = "res://tools/check_balance_dynamic.gd" }
)

$failed = 0
foreach ($chk in $checks) {
    Write-Host ">>> 執行: $($chk.Name)" -ForegroundColor Yellow
    & $GodotExe --headless --path $ProjectRoot --script $chk.Script
    $code = $LASTEXITCODE
    if ($code -eq 0) {
        Write-Host "    [PASS] exit=0`n" -ForegroundColor Green
    } else {
        Write-Host "    [FAIL] exit=$code`n" -ForegroundColor Red
        $failed++
    }
}

Write-Host "=========================================" -ForegroundColor Cyan
if ($failed -eq 0) {
    Write-Host "全部 $($checks.Count) 項回歸驗證通過 (0 errors)!" -ForegroundColor Green
    exit 0
} else {
    Write-Host "共有 $failed / $($checks.Count) 項驗證失敗，請檢視上方輸出。" -ForegroundColor Red
    exit 1
}
