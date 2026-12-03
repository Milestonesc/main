# 윈메모리클리너 권장 설정 적용 (미니PC용)
# apply.cmd 를 더블클릭하면 관리자 권한으로 이 파일이 실행돼요.
$ErrorActionPreference = 'Stop'
$relaunched = $args -contains '-relaunched'
trap { Write-Host "`n⛔ 오류: $_" -ForegroundColor Red; if ($relaunched) { Read-Host '엔터를 누르면 닫혀요' }; exit 1 }
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()

# ── 설정값 (바꾸고 싶으면 여기만 고치세요) ──────────────────────────
$FreeBelowPercent = 10   # 남은 메모리가 10% 아래(= 90% 이상 사용)일 때만 자동 정리. 같은 조건이면 5분에 한 번까지
# 정리 범위: 작업 메모리(128) + 수정된 페이지(4) + 우선순위 낮은 대기 캐시(32)
# 대기 캐시 전체(16)와 시스템 파일 캐시(64)는 비우면 오히려 느려질 수 있어 뺐어요.
$MemoryAreas = 128 + 4 + 32
# ────────────────────────────────────────────────────────────────────

$settings = [ordered]@{
  AutoUpdate                   = 0                  # 자동 업데이트 끄기 (검증 없이 내려받는 문제 때문에)
  AutoOptimizationMemoryUsage  = $FreeBelowPercent
  AutoOptimizationInterval     = 0                  # 시간마다 정리는 끄기 (메모리 기준으로만)
  MemoryAreas                  = $MemoryAreas
  RunOnStartup                 = 1                  # 윈도우 켜질 때 자동 실행
  StartMinimized               = 1                  # 작업 표시줄 알림 영역에서 조용히 시작
  CloseToTheNotificationArea   = 1                  # X를 눌러도 꺼지지 않고 알림 영역으로
  ShowOptimizationNotifications = 1                 # 정리하면 알림 표시
  TrayIconShowMemoryUsage      = 1                  # 알림 영역 아이콘에 사용률 숫자
  TrayIconWarningLevel         = 80                 # 아이콘 색: 80% 노랑
  TrayIconDangerLevel          = 90                 #            90% 빨강
}

function Step($m) { Write-Host "▶ $m" -ForegroundColor Cyan }

# 관리자 권한이 아니면 다시 실행 (설정이 HKLM에 있어서 필요해요)
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
  Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -relaunched"
  exit
}

Step '윈메모리클리너 찾는 중'
$exe = (Get-Process WinMemoryCleaner -ErrorAction SilentlyContinue | Select-Object -First 1).Path
if (-not $exe) {
  $candidates = @(
    "$env:LOCALAPPDATA\Microsoft\WinGet\Links\WinMemoryCleaner.exe",
    "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\*WinMemoryCleaner*\WinMemoryCleaner.exe",
    "$env:ProgramFiles\WinGet\Packages\*WinMemoryCleaner*\WinMemoryCleaner.exe",
    "$env:ProgramFiles\WinMemoryCleaner\WinMemoryCleaner.exe",
    "${env:ProgramFiles(x86)}\WinMemoryCleaner\WinMemoryCleaner.exe",
    "$env:USERPROFILE\Downloads\WinMemoryCleaner.exe",
    "$env:USERPROFILE\Desktop\WinMemoryCleaner.exe"
  )
  $exe = $candidates | ForEach-Object { Get-Item $_ -ErrorAction SilentlyContinue } | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $exe) {
  $cmd = Get-Command WinMemoryCleaner.exe -ErrorAction SilentlyContinue
  if ($cmd) { $exe = $cmd.Source }
}
if ($exe) { Write-Host "  $exe" } else { Write-Host '  찾지 못했어요. 설정만 저장하고, 프로그램은 직접 다시 켜 주세요.' -ForegroundColor Yellow }

Step '실행 중이면 끄기 (끄면서 옛 설정을 덮어쓰지 않게)'
Get-Process WinMemoryCleaner -ErrorAction SilentlyContinue | ForEach-Object { $_.Kill(); $_.WaitForExit(5000) | Out-Null }

Step '설정 저장 (HKLM\SOFTWARE\WinMemoryCleaner)'
$key = 'HKLM:\SOFTWARE\WinMemoryCleaner'
if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
$before = Get-ItemProperty -Path $key -ErrorAction SilentlyContinue
foreach ($name in $settings.Keys) {
  $old = if ($before -and $before.PSObject.Properties[$name]) { $before.$name } else { '(기본값)' }
  New-ItemProperty -Path $key -Name $name -Value ([int]$settings[$name]) -PropertyType DWord -Force | Out-Null
  Write-Host ("  {0,-30} {1} → {2}" -f $name, $old, $settings[$name])
}

if ($exe) {
  Step '다시 켜기 (켜질 때 시작 프로그램 등록도 함께 돼요)'
  Start-Process -FilePath $exe
  Start-Sleep -Seconds 5
  if (Get-ScheduledTask -TaskName 'Windows Memory Cleaner' -ErrorAction SilentlyContinue) {
    Write-Host '  시작 프로그램 등록 확인' -ForegroundColor Green
  } else {
    Write-Host '  시작 프로그램 등록을 확인하지 못했어요. 프로그램 설정에서 "윈도우 시작 시 실행"을 켜 주세요.' -ForegroundColor Yellow
  }
}

Write-Host "`n✅ 끝. 메모리 사용이 $((100 - $FreeBelowPercent))% 를 넘으면 자동으로 정리하고 알림을 띄워요." -ForegroundColor Green
if ($relaunched) { Read-Host '엔터를 누르면 닫혀요' }
