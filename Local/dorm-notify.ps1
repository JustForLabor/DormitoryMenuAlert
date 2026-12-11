# dorm-notify.ps1 <today|tomorrow> <breakfast|lunch|dinner> <kb|sunglim|surim>
# 학교 서버에 그 날·끼니 메뉴를 물어보고 Windows 알림(토스트)으로 띄운다.
# 작업 스케줄러가 알림 규칙의 시각마다 실행한다 (dorm-sync.ps1 이 작업을 만든다).
param([Parameter(Mandatory)][string]$Day, [Parameter(Mandatory)][string]$Meal, [Parameter(Mandatory)][string]$Dorm)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

try {
    $out = & ssh -o BatchMode=yes -o ConnectTimeout=15 comunix "cd ~/Unix_Programming/Dormitory_Menu_Alert && ./dorm-menu --dorm $Dorm show $Day $Meal" 2>&1
    if ($LASTEXITCODE -ne 0) { throw ($out -join "`n") }
    $lines = @($out | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    $title = $lines[0]
    $body  = ($lines | Select-Object -Skip 1) -join "`n"
} catch {
    $title = '식단 알리미: 서버에 연결하지 못했습니다'
    $body  = "$_"
}

[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
$esc = { param($s) [System.Security.SecurityElement]::Escape($s) }
$t = & $esc $title
$b = & $esc $body
$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
$xml.LoadXml('<toast><visual><binding template="ToastGeneric"><text>' + $t + '</text><text>' + $b + '</text></binding></visual></toast>')
$appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show([Windows.UI.Notifications.ToastNotification]::new($xml))
