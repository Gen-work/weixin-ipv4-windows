#Requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Check', 'Enable', 'Restore')]
    [string]$Action = 'Check',
    [string]$ProgramPath
)

# One stable identifier. Never enumerate/delete by display name or by executable.
$script:RuleId = 'WeixinV4-e210b482-81a6-4ea2-b8cd-57726e5156c5'
$script:Title = 'Weixin IPv4 - block outbound IPv6 2000::/3'
$script:Prefix = '2000::/3'

function Resolve-WeixinPath {
    param([string]$Path)
    if (-not $Path) {
        $found = @(Get-Process -Name Weixin -ErrorAction SilentlyContinue |
            Where-Object { $_.Path } | Select-Object -ExpandProperty Path -Unique)
        if ($found.Count -ne 1) {
            throw 'Open Weixin first or specify the full -ProgramPath of Weixin.exe.'
        }
        $Path = $found[0]
    }
    if ($Path -notmatch '^[a-zA-Z]:\\' -or $Path -match '[*?"\r\n]') {
        throw 'Expected a local absolute path to Weixin.exe.'
    }
    $file = Get-Item -LiteralPath $Path -ErrorAction Stop
    if ($file.PSIsContainer -or $file.Name -ne 'Weixin.exe' -or
        $file.FullName -notmatch '^[a-zA-Z]:\\' -or $file.LinkType) {
        throw 'Expected a regular file named Weixin.exe.'
    }
    return $file.FullName
}

function Get-WeixinRule {
    param([string]$Store)
    try {
        Get-NetFirewallRule -PolicyStore $Store -Name $script:RuleId -ErrorAction Stop
    } catch {
        if ($_.FullyQualifiedErrorId -notlike 'CmdletizationQuery_NotFound_InstanceID,*') {
            throw
        }
    }
}

function Test-WeixinScope {
    param($Rule, [string]$Path)
    if (-not $Rule -or $Rule.Name -ne $script:RuleId -or $Rule.DisplayName -ne $script:Title -or
        $Rule.Direction -ne 'Outbound' -or $Rule.Action -ne 'Block' -or $Rule.Profile -ne 'Any') {
        return $false
    }
    $app = $Rule | Get-NetFirewallApplicationFilter -ErrorAction Stop
    $addr = $Rule | Get-NetFirewallAddressFilter -ErrorAction Stop
    $ports = $Rule | Get-NetFirewallPortFilter -ErrorAction Stop
    return ($app.Program -match '^[a-z]:\\.+\\Weixin\.exe$' -and
        (-not $Path -or $app.Program -eq $Path) -and
        ($addr.RemoteAddress -join ',') -eq $script:Prefix -and
        ($addr.LocalAddress -join ',') -eq 'Any' -and $ports.Protocol -eq 'Any')
}

function Assert-WeixinActive {
    param([string]$Path)
    foreach ($store in 'PersistentStore', 'ActiveStore') {
        $r = Get-WeixinRule -Store $store
        if (-not (Test-WeixinScope -Rule $r -Path $Path) -or
            $r.Enabled -ne 'True' -or $r.PrimaryStatus -ne 'OK') {
            throw "Incorrect or inactive rule in $store."
        }
        if ($store -eq 'ActiveStore' -and
            ($r.PolicyStoreSourceType -ne 'Local' -or
             'Enforced' -notin @($r.EnforcementStatus | ForEach-Object { $_.ToString() }))) {
            throw 'Windows does not report this local rule as enforced.'
        }
    }
}

function Assert-WeixinAbsent {
    foreach ($store in 'PersistentStore', 'ActiveStore') {
        if (Get-WeixinRule -Store $store) { throw "Rule still present in $store." }
    }
}

function Set-WeixinPolicy {
    param([Parameter(Mandatory)][ValidateSet('Enable','Restore')][string]$Action,
          [string]$ProgramPath)
    $current = Get-WeixinRule -Store PersistentStore
    if ($Action -eq 'Restore') {
        if ($current) {
            if (-not (Test-WeixinScope -Rule $current)) {
                throw 'Rule identity or scope changed. Refusing to remove it.'
            }
            Remove-NetFirewallRule -PolicyStore PersistentStore -Name $script:RuleId -ErrorAction Stop
        }
        Assert-WeixinAbsent
        return
    }
    if (-not $ProgramPath -or $ProgramPath -notmatch '^[a-z]:\\.+\\Weixin\.exe$') {
        throw 'Missing or invalid Weixin.exe path.'
    }
    if ($current) {
        Assert-WeixinActive -Path $ProgramPath
        return
    }
    Assert-WeixinAbsent
    $params = @{
        Name = $script:RuleId
        DisplayName = $script:Title
        Description = 'Weixin IPv4 for Windows. Restore.cmd removes only this rule.'
        PolicyStore = 'PersistentStore'
        Program = $ProgramPath
        Direction = 'Outbound'
        Action = 'Block'
        Protocol = 'Any'
        RemoteAddress = $script:Prefix
        Profile = 'Any'
        Enabled = 'True'
        ErrorAction = 'Stop'
    }
    New-NetFirewallRule @params | Out-Null
    try {
        Assert-WeixinActive -Path $ProgramPath
    } catch {
        $failure = $_.Exception.Message
        # This invocation created the previously absent ID. Never change other rules.
        Remove-NetFirewallRule -PolicyStore PersistentStore -Name $script:RuleId -ErrorAction Stop
        Assert-WeixinAbsent
        throw "Verification failed. The new rule was removed. $failure"
    }
}

# Loading these functions for offline tests must not apply any settings.
if ($MyInvocation.InvocationName -eq '.') { return }

$ErrorActionPreference = 'Stop'
try {
    if ($env:OS -ne 'Windows_NT') { throw 'Windows is required.' }
    if ($Action -ne 'Restore') { $ProgramPath = Resolve-WeixinPath -Path $ProgramPath }
    $current = Get-WeixinRule -Store PersistentStore
    if ($Action -eq 'Check' -or ($Action -eq 'Enable' -and $current)) {
        if ($current) {
            Assert-WeixinActive -Path $ProgramPath
            Write-Output 'ON: matching persistent and active Weixin.exe rule verified (2000::/3).'
        } else {
            Assert-WeixinAbsent
            Write-Output 'OFF: Weixin.exe found. No rule belonging to this tool in either store.'
        }
        exit 0
    }
    if ($Action -eq 'Restore' -and -not $current) {
        Assert-WeixinAbsent
        Write-Output 'OFF: already restored. No change needed.'
        exit 0
    }
    if ($current -and -not (Test-WeixinScope -Rule $current)) {
        throw 'Unexpected rule with the same name. No changes made.'
    }
    $who = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($who.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Set-WeixinPolicy -Action $Action -ProgramPath $ProgramPath
    } else {
        Write-Output "Requesting administrator approval for $Action (only the Weixin.exe rule)."
        $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $arguments = '-NoLogo -NoProfile -NonInteractive -File "{0}" -Action {1}' -f $PSCommandPath, $Action
        if ($Action -eq 'Enable') { $arguments += ' -ProgramPath "{0}"' -f $ProgramPath }
        $child = Start-Process -FilePath $ps -ArgumentList $arguments -Verb RunAs -Wait -PassThru -WindowStyle Hidden
        if ($child.ExitCode -ne 0) {
            throw 'Elevated operation failed. Run Check.cmd to confirm state. Check local policy or run from an administrator terminal for details.'
        }
    }
    if ($Action -eq 'Restore') {
        Assert-WeixinAbsent
        Write-Output 'OFF: the Weixin rule is absent from persistent and active policy.'
    } else {
        Assert-WeixinActive -Path $ProgramPath
        Write-Output 'ON: persistent and active rule verified. Run Restore.cmd to undo.'
    }
} catch {
    Write-Error -Message $_.Exception.Message -ErrorAction Continue
    exit 1
}
