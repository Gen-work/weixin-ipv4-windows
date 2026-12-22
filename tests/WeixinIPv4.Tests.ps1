# Run with Windows PowerShell 5.1 -NoProfile. No elevation or Pester required.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Keep NetSecurity unavailable even if a mock is missing.
if (Get-Module -Name NetSecurity) {
    throw 'Run the tests in a fresh PowerShell process with -NoProfile.'
}
Import-Module Microsoft.PowerShell.Management
Import-Module Microsoft.PowerShell.Utility
$PSModuleAutoLoadingPreference = 'None'

$script:TestPath = 'C:\Apps\Weixin.exe'

function Reset-FirewallMock {
    $script:Mock = @{
        Rules = @{}
        Created = @()
        Removed = @()
        ActiveReads = 0
        ActiveMode = 'Normal'
    }
}

function New-NetFirewallRule {
    [CmdletBinding()]
    param(
        [string]$Name, [string]$DisplayName, [string]$Description,
        [string]$Group, [string]$Program, [string[]]$RemoteAddress,
        [string]$Profile, [string]$Action, [string]$Direction,
        [string]$Enabled = 'True', [string]$Protocol = 'Any',
        [string]$PolicyStore = 'PersistentStore'
    )
    $script:Mock.Created += $Name
    if ($PolicyStore -ne 'PersistentStore' -or !$Name -or $script:Mock.Rules.ContainsKey($Name)) {
        throw 'Unexpected store, empty name or duplicate rule.'
    }
    $rule = [pscustomobject]@{
        Name = $Name
        DisplayName = $DisplayName
        Description = $Description
        Group = $Group
        Program = $Program
        RemoteAddress = $RemoteAddress
        Profile = $Profile
        Action = $Action
        Direction = $Direction
        Enabled = $Enabled
        Protocol = $Protocol
        PrimaryStatus = 'OK'
        EnforcementStatus = 'Enforced'
        PolicyStoreSource = 'PersistentStore'
        PolicyStoreSourceType = 'Local'
    }
    $script:Mock.Rules[$Name] = $rule
    $rule
}

function Get-NetFirewallRule {
    [CmdletBinding()]
    param([string]$Name, [string]$PolicyStore = 'PersistentStore')
    if (!$Name -or $Name -ne $script:RuleId) { throw 'Expected the exact rule ID.' }
    $active = $PolicyStore -eq 'ActiveStore'
    if ($active) { $script:Mock.ActiveReads++ }
    if (!$active -and $PolicyStore -ne 'PersistentStore') {
        throw 'Unexpected policy store.'
    }
    if ($active -and $script:Mock.ActiveMode -eq 'Foreign') {
        return [pscustomobject]@{Name=$Name; PolicyStoreSourceType='GroupPolicy'}
    }
    if (!$script:Mock.Rules.ContainsKey($Name) -or ($active -and $script:Mock.ActiveMode -eq 'Missing')) {
        # Match the cmdlet's terminating error for a missing -Name, not an empty result.
        $missing = [System.Management.Automation.ErrorRecord]::new(
            [Exception]::new('No such instance.'),
            'CmdletizationQuery_NotFound_InstanceID',
            [System.Management.Automation.ErrorCategory]::ObjectNotFound, $Name)
        $PSCmdlet.ThrowTerminatingError($missing)
    }
    $copy = $script:Mock.Rules[$Name].PSObject.Copy()
    if ($active) {
        switch ($script:Mock.ActiveMode) {
            'WrongProgram' { $copy.Program = 'C:\Apps\Different.exe' }
            'NotEnforced'  { $copy.EnforcementStatus = 'LocalFirewallRulesDisallowed' }
            'GroupPolicy'  { $copy.PolicyStoreSourceType = 'GroupPolicy' }
        }
    }
    $copy
}

function Get-NetFirewallApplicationFilter {
    [CmdletBinding()]
    param([Parameter(ValueFromPipeline)]$AssociatedNetFirewallRule)
    process { [pscustomobject]@{ Program = $AssociatedNetFirewallRule.Program } }
}

function Get-NetFirewallAddressFilter {
    [CmdletBinding()]
    param([Parameter(ValueFromPipeline)]$AssociatedNetFirewallRule)
    process {
        [pscustomobject]@{
            LocalAddress = 'Any'
            RemoteAddress = $AssociatedNetFirewallRule.RemoteAddress
        }
    }
}

function Get-NetFirewallPortFilter {
    [CmdletBinding()]
    param([Parameter(ValueFromPipeline)]$AssociatedNetFirewallRule)
    process {
        [pscustomobject]@{
            Protocol = $AssociatedNetFirewallRule.Protocol
            LocalPort = 'Any'
            RemotePort = 'Any'
        }
    }
}

function Remove-NetFirewallRule {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Name, [string]$PolicyStore = 'PersistentStore')
    $script:Mock.Removed += $Name
    if ($PolicyStore -ne 'PersistentStore' -or !$script:Mock.Rules.ContainsKey($Name)) {
        throw 'Expected removal by exact name from PersistentStore.'
    }
    $script:Mock.Rules.Remove($Name)
}

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (!$Condition) { throw $Message }
}

function Assert-Throws {
    param([scriptblock]$Operation, [string]$Message)
    try { & $Operation | Out-Null } catch { return }
    throw $Message
}

function Invoke-PolicyTest {
    param([string]$Title, [scriptblock]$Body)
    Reset-FirewallMock
    try { & $Body | Out-Null } catch { throw "FAIL $Title - $($_.Exception.Message)" }
    Write-Host "PASS $Title"
}

. (Join-Path $PSScriptRoot '..\WeixinIPv4.ps1')

Invoke-PolicyTest 'Enable installs one persistent outbound block for Weixin only' {
    Set-WeixinPolicy -Action Enable -ProgramPath $script:TestPath
    $rule = $script:Mock.Rules[$script:RuleId]
    Assert-True ($script:Mock.Created.Count -eq 1 -and $script:Mock.Rules.Count -eq 1) 'Expected one new rule.'
    Assert-True ($rule.Program -eq $script:TestPath) 'Wrong executable.'
    Assert-True (($rule.RemoteAddress -join ',') -eq '2000::/3') 'Wrong IPv6 range.'
    Assert-True ($rule.Direction -eq 'Outbound' -and $rule.Action -eq 'Block') 'Wrong direction or action.'
    Assert-True ($rule.Enabled -eq 'True' -and $rule.Profile -eq 'Any' -and $rule.Protocol -eq 'Any') 'Wrong rule scope.'
    Assert-True ($script:Mock.ActiveReads -gt 0) 'The active policy was never checked.'
    Set-WeixinPolicy -Action Enable -ProgramPath $script:TestPath
    Assert-True ($script:Mock.Created.Count -eq 1 -and !$script:Mock.Removed.Count) 'Repeated enable rewrote a rule.'
}

Invoke-PolicyTest 'Restore is idempotent and preserves another rule with the same display name' {
    Set-WeixinPolicy -Action Enable -ProgramPath $script:TestPath
    $other = $script:Mock.Rules[$script:RuleId].PSObject.Copy()
    $other.Name += '-other'
    $script:Mock.Rules[$other.Name] = $other
    Set-WeixinPolicy -Action Restore
    Set-WeixinPolicy -Action Restore
    Assert-True ($script:Mock.Rules.Count -eq 1 -and $script:Mock.Rules.ContainsKey($other.Name)) 'Unrelated rule changed.'
    Assert-True (($script:Mock.Removed -join ',') -eq $script:RuleId) 'Expected exactly one removal.'
}

Invoke-PolicyTest 'Enable and restore both reject an existing ID with unrelated scope' {
    Set-WeixinPolicy -Action Enable -ProgramPath $script:TestPath
    $script:Mock.Rules[$script:RuleId].Program = 'C:\Apps\Other.exe'
    Assert-Throws { Set-WeixinPolicy -Action Enable -ProgramPath $script:TestPath } 'Enable accepted a collision.'
    Assert-Throws { Set-WeixinPolicy -Action Restore } 'Restore accepted a collision.'
    Assert-True ($script:Mock.Created.Count -eq 1 -and !$script:Mock.Removed.Count) 'A conflicting rule was rewritten.'
}

Invoke-PolicyTest 'An ActiveStore-only collision prevents creation' {
    $script:Mock.ActiveMode = 'Foreign'
    Assert-Throws { Set-WeixinPolicy -Action Enable -ProgramPath $script:TestPath } 'Expected a collision.'
    Assert-True (!$script:Mock.Created.Count -and !$script:Mock.Removed.Count) 'The collision caused a write.'
}

foreach ($failureMode in 'Missing', 'WrongProgram', 'NotEnforced', 'GroupPolicy') {
    Invoke-PolicyTest "Failed active verification rolls back the new rule ($failureMode)" {
        $script:Mock.ActiveMode = $failureMode
        Assert-Throws { Set-WeixinPolicy -Action Enable -ProgramPath $script:TestPath } 'Expected verification failure.'
        Assert-True (($script:Mock.Created -join ',') -eq $script:RuleId) 'Test did not reach creation.'
        Assert-True (($script:Mock.Removed -join ',') -eq $script:RuleId) 'Rollback did not remove just the new rule.'
        Assert-True (!$script:Mock.Rules.Count) 'The rule remains after rollback.'
    }
}

Invoke-PolicyTest 'Failed verification does not remove a pre-existing rule' {
    Set-WeixinPolicy -Action Enable -ProgramPath $script:TestPath
    $script:Mock.ActiveMode = 'Missing'
    Assert-Throws { Set-WeixinPolicy -Action Enable -ProgramPath $script:TestPath } 'Expected inactive rule to be rejected.'
    Assert-True ($script:Mock.Created.Count -eq 1 -and !$script:Mock.Removed.Count) 'Existing rule was rewritten.'
}
