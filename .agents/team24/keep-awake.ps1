# Keeps Windows awake while this window is open. Does not change power settings.
Add-Type -Name Power -Namespace Win -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);'
Write-Host 'PC will not sleep while this window is open.'
while ($true) { [void][Win.Power]::SetThreadExecutionState([uint32]2147483649); Start-Sleep 30 }
