# dorm.ps1 - PC에서 쓰는 명령. 서버의 dorm-menu 를 실행하고, 알림 규칙이 바뀌면 PC 알림도 자동으로 맞춘다.
#   .\dorm.ps1 alarm add 내일 아침 21:00     규칙 등록 + Windows 작업 자동 등록
#   .\dorm.ps1 alarm list                   규칙 보기
#   .\dorm.ps1 alarm del 1                  규칙 삭제 + Windows 작업 자동 정리
#   .\dorm.ps1 today | week | next ...      그 외 명령은 서버 dorm-menu 에 그대로 전달
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$q = ($args | ForEach-Object { "'" + ($_ -replace "'", "'\''") + "'" }) -join ' '
& ssh -o BatchMode=yes comunix "cd ~/Unix_Programming/Dormitory_Menu_Alert && ./dorm-menu $q"
$rc = $LASTEXITCODE
if ($rc -eq 0 -and $args.Count -ge 2 -and $args[0] -eq 'alarm' -and $args[1] -in 'add', 'del') {
    & (Join-Path $PSScriptRoot 'dorm-sync.ps1')
}
exit $rc
