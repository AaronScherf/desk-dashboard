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
        # Windows may stop just the wrapper. Capture its direct Node child first.
        $action = $existing.Actions[0]
        $launcherName = [IO.Path]::GetFileName($action.Execute)
        $launchers = @(Get-CimInstance Win32_Process -Filter "Name = '$launcherName'" | Where-Object {
            $_.ExecutablePath -eq $action.Execute -and $_.CommandLine.TrimEnd().EndsWith($action.Arguments.TrimEnd())
        })
        if ($launchers.Count -gt 1) { throw 'Multiple matching launchers. Check the running tasks.' }
        $children = @()
        if ($launchers.Count -eq 1) {
            $children = @(Get-CimInstance Win32_Process -Filter "Name='node.exe' AND ParentProcessId=$($launchers[0].ProcessId)")
        }
        Stop-ScheduledTask -InputObject $existing
        foreach ($child in $children) {
            $current = Get-CimInstance Win32_Process -Filter "ProcessId=$($child.ProcessId)"
            if ($current -and $current.CreationDate -eq $child.CreationDate) {
                Stop-Process -Id $child.ProcessId
            }
        }
        Unregister-ScheduledTask -InputObject $existing -Confirm:$false
    }
    return
}

$directory = $PSScriptRoot
$node = (Get-Command node.exe).Source
if ([version](& $node --version).TrimStart('v') -lt [version]'22.13.0') {
    throw 'Install Node.js 22.13 or newer.'
}
if ($Role -eq 'QuotaDesk') {
    if (!$QuotaDeskPath) { throw 'Specify -QuotaDeskPath pointing to a Quota Desk checkout.' }
    $directory = (Resolve-Path -LiteralPath $QuotaDeskPath).Path
    $entry = 'bin/quota-desk.mjs'
} else {
    $entry = 'dashboard.mjs'
    if (!(Test-Path -LiteralPath "$directory/.env" -PathType Leaf)) {
        throw 'Create the .env file described in the README first.'
    }
    $isIPv4 = $Address -match '^\d{1,3}(\.\d{1,3}){3}$' -and ($Address -as [ipaddress])
    $isSubnet = $Address -match '^(10|192\.168|172\.(1[6-9]|2[0-9]|3[01]))\.' -and
        $Address -match '^\d{1,3}\.\d{1,3}\.\d{1,3}\.\*$' -and ($Address.Replace('*','0') -as [ipaddress])
    $isHostName = $Address -match '^[a-z0-9][a-z0-9.-]*$' -and
        [Uri]::CheckHostName($Address) -eq [UriHostNameType]::Dns
    if ($Role -eq 'Host' -and !$isIPv4 -and !$isSubnet) {
        throw 'Specify a host IPv4 address or a private subnet such as 192.168.1.*'
    }
    if ($Role -eq 'Collector' -and !$isIPv4 -and !$isHostName) {
        throw 'Specify the dashboard computer name or IPv4 address.'
    }
}
if (!(Test-Path -LiteralPath "$directory/$entry" -PathType Leaf)) { throw "Missing $entry" }
$source = Join-Path $PSScriptRoot 'DashboardLauncher.cs'
$hash = (Get-FileHash -LiteralPath $source).Hash.Substring(0, 12)
$launcher = Join-Path $PSScriptRoot "DashboardLauncher-$hash.exe"
if (!(Test-Path -LiteralPath $launcher)) {
    $compiler = Join-Path $env:WINDIR 'Microsoft.NET/Framework/v4.0.30319/csc.exe'
    & $compiler /nologo /target:winexe "/out:$launcher" $source
    if ($LASTEXITCODE -ne 0) { throw 'Dashboard launcher compilation failed.' }
}
$arguments = '"{0}" {1}' -f $node, $Role
if ($Role -ne 'QuotaDesk') { $arguments += " $Address" }
if ($Role -eq 'Collector') { $arguments += ' "' + $Name + '"' }
$action = New-ScheduledTaskAction -WorkingDirectory $directory -Execute $launcher -Argument $arguments
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -RestartCount 10 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
if ($existing -and $existing.State -eq 'Running') {
    throw "Task already running. Use -Remove before changing its settings."
}
Register-ScheduledTask -TaskName $taskName -Description $description -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
if (!$RegisterOnly) { Start-ScheduledTask -TaskName $taskName }
Get-ScheduledTask -TaskName $taskName | Select-Object TaskName,State
