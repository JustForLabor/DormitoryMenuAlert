# dorm-sync.ps1 - 서버의 알림 규칙을 Windows 작업 스케줄러와 맞춘다.
#   서버 규칙 한 줄 = 작업 하나 (DormMenu-<날>-<끼니>-<HHMM>-<학사>). 없어진 규칙의 작업은 지운다.
#   DormMenu-Sync 작업이 로그인할 때와 5분마다 이 스크립트를 실행한다.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$notify = Join-Path $PSScriptRoot 'dorm-notify.ps1'
$self   = Join-Path $PSScriptRoot 'dorm-sync.ps1'

function New-PsAction($file, $extra) {
    New-ScheduledTaskAction -Execute 'powershell.exe' `
        -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$file`" $extra"
}
# StartWhenAvailable: 알림 시각에 PC가 꺼져 있었으면 켜진 뒤 바로 실행
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 2)

# 동기화 작업 자체 (없으면 만든다)
if (-not (Get-ScheduledTask -TaskName 'DormMenu-Sync' -ErrorAction SilentlyContinue)) {
    $trg = @((New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME),
             (New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 5)))
    Register-ScheduledTask -TaskName 'DormMenu-Sync' -Action (New-PsAction $self '') `
        -Trigger $trg -Settings $settings | Out-Null
}

$raw = & ssh -o BatchMode=yes -o ConnectTimeout=15 comunix 'cd ~/Unix_Programming/Dormitory_Menu_Alert && ./dorm-menu alarm list raw' 2>&1
if ($LASTEXITCODE -ne 0) { throw "서버에서 알림 규칙을 읽지 못했습니다: $($raw -join ' ')" }

$want = @{}
foreach ($line in @($raw | ForEach-Object { "$_".Trim() } | Where-Object { $_ })) {
    if ($line -notmatch '^(today|tomorrow) (breakfast|lunch|dinner) (\d\d):(\d\d) (kb|sunglim|surim)$') { continue }
    $day, $meal, $hh, $mm, $dorm = $Matches[1], $Matches[2], $Matches[3], $Matches[4], $Matches[5]
    $name = "DormMenu-$day-$meal-$hh$mm-$dorm"
    $want[$name] = $true
    Register-ScheduledTask -TaskName $name -Force -Settings $settings `
        -Action (New-PsAction $notify "$day $meal $dorm") `
        -Trigger (New-ScheduledTaskTrigger -Daily -At "${hh}:${mm}") | Out-Null
}
Get-ScheduledTask -TaskName 'DormMenu-*' | Where-Object { $_.TaskName -ne 'DormMenu-Sync' -and -not $want.ContainsKey($_.TaskName) } |
    ForEach-Object { Unregister-ScheduledTask -TaskName $_.TaskName -Confirm:$false }
"동기화 완료: 규칙 $($want.Count)개"
