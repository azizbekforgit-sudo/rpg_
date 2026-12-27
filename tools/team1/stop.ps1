# Closes the agent windows (all teams) and their helper windows. Nothing else is touched.
param([switch]$List, [int]$Keep = 0)
$agent = '-n (A[1-7]|S[1-4]|BOSS)\s.*\.agents/team'
$awake = '-File\s+"?\.agents\\team[123456789]?\\keep-awake\.ps1'
$board = 'team[123456789][\\/]launch\.py'
function Find-Team {
    @(Get-CimInstance Win32_Process | Where-Object {
        $_.ProcessId -ne $PID -and $_.ProcessId -ne $Keep -and $_.CommandLine -and
        (($_.Name -match '^(cmd|claude|node)\.exe$' -and $_.CommandLine -match $agent) -or
         ($_.Name -match '^powershell\.exe$' -and $_.CommandLine -match $awake) -or
         ($Keep -eq 0 -and $_.Name -match '^(python[\d.]*|py)\.exe$' -and $_.CommandLine -match $board))
    })
}
$found = @(Find-Team)
if ($List) { $found | ForEach-Object { Write-Host $_.ProcessId $_.Name }; exit 0 }
# the launcher first, or it would open closed windows again; then cmd windows with claude inside
foreach ($p in ($found | Sort-Object { if ($_.Name -match '^py') { 0 } elseif ($_.Name -eq 'cmd.exe') { 1 } else { 2 } })) {
    & taskkill.exe /PID $p.ProcessId /T /F 2>&1 | Out-Null
}
if ($found.Count) { Start-Sleep -Seconds 2 }
$left = @(Find-Team)
if ($left.Count) {
    Write-Host "Not closed: $($left.Count). Close these windows by hand:" ($left.ProcessId -join ', ')
    exit 1
}
Write-Host "Closed: $($found.Count). Files are kept."
exit 0
