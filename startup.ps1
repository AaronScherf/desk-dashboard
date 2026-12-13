[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Host','Collector','QuotaDesk')]
    [string]$Role,
    [string]$Address,
    [ValidatePattern('^[a-zA-Z0-9 ._-]{1,64}$')]
    [string]$Name = $env:COMPUTERNAME,
    [string]$QuotaDeskPath,
    [switch]$RegisterOnly,
    [switch]$Remove
)
$ErrorActionPreference = 'Stop'
$taskName = "Desk Dashboard - $Role"
$description = 'Desk Dashboard managed login task'
$user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$existing = Get-ScheduledTask -ErrorAction Stop | Where-Object {
    $_.TaskName -eq $taskName -and $_.TaskPath -eq '\'
}
if ($existing -and $existing.Description -ne $description) {
    throw "Another task already uses $taskName."
}
if ($Remove) {
    if ($existing) {
        Stop-ScheduledTask -InputObject $existing
        Unregister-ScheduledTask -InputObject $existing -Confirm:$false
    }
    return
}

$directory = $PSScriptRoot
$node = (Get-Command node.exe).Source
if ([version](& $node --version).TrimStart('v') -lt [version]'22.13.0') {
    throw 'Install Node.js 22.13 or newer.'
}
$arguments = @()
if ($Role -eq 'QuotaDesk') {
    if (!$QuotaDeskPath) { throw 'Specify -QuotaDeskPath pointing to a Quota Desk checkout.' }
    $directory = (Resolve-Path -LiteralPath $QuotaDeskPath).Path
    $entry = 'bin/quota-desk.mjs'
} else {
    $entry = 'dashboard.mjs'
    if (!(Test-Path -LiteralPath "$directory/.env" -PathType Leaf)) {
        throw 'Create the .env file described in the README first.'
    }
    if ($Address -notmatch '^\d{1,3}(\.\d{1,3}){3}$' -or !($Address -as [ipaddress])) {
        throw 'Specify -Address with the host IPv4 address.'
    }
    $arguments += '--env-file=.env'
}
if (!(Test-Path -LiteralPath "$directory/$entry" -PathType Leaf)) { throw "Missing $entry" }
$arguments += $entry
$setup = ''
if ($Role -eq 'Host') { $setup = '$env:DESK_BIND = ''' + $Address + '''' }
if ($Role -eq 'Collector') {
    $setup = '$env:DESK_NAME = ''' + $Name + ''''
    $arguments += @('collect', "http://${Address}:4320")
}
# Keep the launcher alive and return Node's exit status to Task Scheduler.
$quotedNode = $node.Replace("'", "''")
$line = "& '$quotedNode' " + ($arguments -join ' ')
$command = $setup + [Environment]::NewLine + $line + [Environment]::NewLine + 'exit $LASTEXITCODE'
$action = New-ScheduledTaskAction -WorkingDirectory $directory -Execute (Get-Command powershell.exe).Source -Argument (
    '-NoProfile -NonInteractive -WindowStyle Hidden -Command "' + $command + '"')
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -RestartCount 10 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
if ($existing -and $existing.State -eq 'Running') {
    throw "Task already running. Use -Remove before changing its settings."
}
Register-ScheduledTask -TaskName $taskName -Description $description -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
if (!$RegisterOnly) { Start-ScheduledTask -TaskName $taskName }
Get-ScheduledTask -TaskName $taskName | Select-Object TaskName,State
