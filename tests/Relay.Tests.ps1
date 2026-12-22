# Windows PowerShell 5.1. No real app, network connection, or administrator rights required.
param([string]$SingBox)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$source = Split-Path -Parent $PSScriptRoot
$stage = Join-Path ([IO.Path]::GetTempPath()) ('Weixin-config-' + [guid]::NewGuid().ToString('N'))
$example = Join-Path $stage 'examples'
$template = Join-Path $example 'sing-box.example.json'
$program = Join-Path $stage 'New-WeixinRelayConfig.ps1'
$local = Join-Path $stage 'relay.local.json'
$mainPath = 'C:\Example (x86)\Weixin 4.2\Weixin.exe'
$appExPath = 'C:\Test [1]\Engine.42+\WeChatAppEx.exe'
$mainRegex = '(?i)^\QC:\E\\E\Qxample (x86)\Weixin 4.2\Weixin.exe\E$'
$appExRegex = '(?i)^\QC:\Test [1]\E\\E\Qngine.42+\WeChatAppEx.exe\E$'
$withHelper = @{ IncludeWeChatAppEx = $true }
$withDns = @{ IncludeWeChatAppEx = $true; UseAppExIPv4Dns = $true }

function Assert-RelayTest($Condition, $Message) {
    if (-not $Condition) { throw $Message }
}

function New-RelayFixture {
    # Duplicate observations of one executable, interface or DNS server are unambiguous.
    @{
        Weixin = @($mainPath, $mainPath)
        WeChatAppEx = @($appExPath, $appExPath)
        Status = 'Valid'
        Publisher = 'Tencent Technology (Shenzhen) Company Limited'
        Interfaces = @(17, 17)
        Addresses = @([pscustomobject]@{ IPAddress='192.0.2.65'; PrefixLength=26; SkipAsSource=$false })
        Servers = @('192.0.2.66', '192.0.2.66')
        Reads = @()
    }
}

# Shadow discovery commands only in this test script and its child scopes.
function Get-Process {
    [CmdletBinding()]
    param([string]$Name)
    Assert-RelayTest ($Name -in 'Weixin','WeChatAppEx') 'Mock received an unexpected process name.'
    $relayFixture.Reads += $Name
    foreach ($path in $relayFixture[$Name]) { [pscustomobject]@{ Path=$path } }
}

function Get-Item {
    [CmdletBinding()]
    param([string]$LiteralPath)
    if ($LiteralPath -in ($relayFixture.Weixin + $relayFixture.WeChatAppEx)) {
        return [pscustomobject]@{ Name=[IO.Path]::GetFileName($LiteralPath); FullName=$LiteralPath; PSIsContainer=$false }
    }
    Microsoft.PowerShell.Management\Get-Item -LiteralPath $LiteralPath
}

function Get-AuthenticodeSignature {
    [CmdletBinding()]
    param([string]$LiteralPath)
    Assert-RelayTest ($LiteralPath -ceq $appExPath) 'Mock expected the helper signature.'
    $relayFixture.Reads += 'Signature'
    $cert = [pscustomobject]@{ Publisher=$relayFixture.Publisher }
    Add-Member -InputObject $cert -MemberType ScriptMethod -Name GetNameInfo -Value {
        param($Kind, $Issuer)
        if ($Kind -ne [Security.Cryptography.X509Certificates.X509NameType]::SimpleName -or $Issuer) {
            throw 'Mock expected the signer simple name.'
        }
        $this.Publisher
    }
    [pscustomobject]@{ Status=$relayFixture.Status; SignerCertificate=$cert }
}

function Get-NetRoute {
    [CmdletBinding()]
    param([string]$AddressFamily, [string]$DestinationPrefix, [string]$PolicyStore)
    Assert-RelayTest ($AddressFamily -eq 'IPv4' -and $DestinationPrefix -eq '0.0.0.0/0' -and $PolicyStore -eq 'ActiveStore') 'Mock expected active IPv4 default routes.'
    $relayFixture.Reads += 'Routes'
    foreach ($index in $relayFixture.Interfaces) { [pscustomobject]@{ InterfaceIndex=$index } }
}

function Get-NetIPAddress {
    [CmdletBinding()]
    param([int]$InterfaceIndex, [string]$AddressFamily, [string]$AddressState)
    Assert-RelayTest ($InterfaceIndex -eq 17 -and $AddressFamily -eq 'IPv4' -and $AddressState -eq 'Preferred') 'Mock expected preferred IPv4 addresses on interface 17.'
    $relayFixture.Reads += 'Addresses'
    $relayFixture.Addresses
}

function Get-DnsClientServerAddress {
    [CmdletBinding()]
    param([int]$InterfaceIndex, [string]$AddressFamily)
    Assert-RelayTest ($InterfaceIndex -eq 17 -and $AddressFamily -eq 'IPv4') 'Mock expected IPv4 DNS on interface 17.'
    $relayFixture.Reads += 'DNS'
    [pscustomobject]@{ ServerAddresses=$relayFixture.Servers }
}

function Test-RelayJson([string]$Path) {
    if ($SingBox) {
        & $SingBox check -c $Path
        Assert-RelayTest ($LASTEXITCODE -eq 0) "sing-box check failed for $Path."
    }
}

function Test-GeneratedRelay([hashtable]$Options) {
    $relayFixture = New-RelayFixture
    & $program @Options -Port 38129 | Out-Null
    $data = Get-Content -LiteralPath $local -Raw -Encoding UTF8 | ConvertFrom-Json
    $expectedReads = @('Weixin')
    $expectedPatterns = @($mainRegex)
    if ($Options['IncludeWeChatAppEx']) {
        $expectedReads += 'WeChatAppEx','Signature'
        $expectedPatterns += $appExRegex
    }
    if ($Options['UseAppExIPv4Dns']) { $expectedReads += 'Routes','Addresses','DNS' }
    $reads = @($relayFixture.Reads | Sort-Object -Unique)
    Assert-RelayTest (-not (Compare-Object $expectedReads $reads)) "Unexpected discovery calls: $reads"

    Assert-RelayTest ($data.inbounds.Count -eq 1 -and $data.inbounds[0].listen -eq '127.0.0.1' -and $data.inbounds[0].listen_port -eq 38129) 'Wrong listener.'
    Assert-RelayTest ($data.inbounds[0].type -eq 'mixed' -and $data.inbounds[0].set_system_proxy -eq $false) 'System proxy must stay off.'
    $rules = $data.route.rules
    Assert-RelayTest ($data.route.find_process -and $rules[0].invert -and $rules[0].action -eq 'reject') 'Missing process check.'
    $patterns = $rules[0].process_path_regex
    Assert-RelayTest ($patterns -is [array] -and ($patterns -join '|') -ceq ($expectedPatterns -join '|')) 'Unexpected path expressions.'
    Assert-RelayTest ($rules[1].ip_version -eq 6 -and $rules[1].action -eq 'reject' -and $rules[-1].action -eq 'reject') 'Missing reject rule.'
    foreach ($i in 2,4) {
        Assert-RelayTest ($rules[$i].ip_is_private -and $rules[$i].action -eq 'reject') 'Private address check missing.'
    }
    Assert-RelayTest ($rules[5].action -eq 'reject' -and '127.0.0.0/8' -in $rules[5].ip_cidr) 'Loopback check missing.'
    Assert-RelayTest ($rules[-2].ip_cidr[0] -eq '0.0.0.0/0' -and $rules[-2].action -eq 'route' -and $data.dns.strategy -eq 'ipv4_only') 'IPv4 policy missing.'
    Assert-RelayTest ($data.outbounds.Count -eq 1 -and $data.outbounds[0].type -eq 'direct' -and $data.outbounds[0].domain_resolver.strategy -eq 'ipv4_only') 'Unexpected outbound.'
    Assert-RelayTest ($rules[3].action -eq 'resolve' -and $rules[3].strategy -eq 'ipv4_only') 'IPv4 resolution missing.'
    Assert-RelayTest ($data.dns.servers[0].type -eq 'local' -and $data.dns.servers[0].tag -eq 'local4') 'Local resolver missing.'
    if ($Options['UseAppExIPv4Dns']) {
        Assert-RelayTest ($null -eq $rules[3].PSObject.Properties['server']) 'Resolve action bypasses DNS rules.'
        Assert-RelayTest ($data.dns.servers.Count -eq 2 -and $data.dns.final -ceq 'local4' -and $data.dns.rules.Count -eq 1) 'Unexpected DNS defaults.'
        $server = $data.dns.servers[1]
        $rule = $data.dns.rules[0]
        Assert-RelayTest ($server.type -eq 'udp' -and $server.tag -ceq 'appEx4' -and $server.server -eq '192.0.2.66') 'Wrong helper resolver.'
        Assert-RelayTest ($rule.action -eq 'route' -and $rule.server -ceq 'appEx4') 'Wrong DNS action.'
        Assert-RelayTest ($rule.process_path_regex.Count -eq 1 -and $rule.process_path_regex[0] -ceq $appExRegex) 'DNS rule must match only the helper.'
        Assert-RelayTest ($rule.default_interface_address.Count -eq 1 -and $rule.default_interface_address[0] -eq '192.0.2.64/26') 'Wrong interface subnet.'
    } else {
        Assert-RelayTest ($rules[3].server -eq 'local4' -and $data.dns.servers.Count -eq 1 -and $null -eq $data.dns.PSObject.Properties['rules']) 'Unexpected DNS overrides.'
    }
    Test-RelayJson $local
    $original = [IO.File]::ReadAllText($local)
    $refused = $false
    try { & $program @Options -Port 38130 | Out-Null } catch [IO.IOException] { $refused = $true }
    Assert-RelayTest ($refused -and [IO.File]::ReadAllText($local) -ceq $original) 'Existing private config should be preserved.'
    [IO.File]::Delete($local)
}

function Assert-RelayRefused([string]$Title, [hashtable]$Changes, [hashtable]$Options) {
    $relayFixture = New-RelayFixture
    foreach ($key in $Changes.Keys) { $relayFixture[$key] = $Changes[$key] }
    $refused = $false
    try { & $program @Options | Out-Null } catch {
        if ($_.Exception.Message -like 'Mock *' -or $_.Exception -is [Management.Automation.ParameterBindingException]) { throw }
        $refused = $true
    }
    Assert-RelayTest ($refused -and -not [IO.File]::Exists($local)) "Expected rejection without writing a config: $Title"
}

New-Item -ItemType Directory -Path $example | Out-Null
try {
    Copy-Item -LiteralPath (Join-Path $source 'New-WeixinRelayConfig.ps1') -Destination $program
    Copy-Item -LiteralPath (Join-Path $source 'examples\sing-box.example.json') -Destination $template
    Test-RelayJson $template
    Test-GeneratedRelay @{}
    Test-GeneratedRelay $withHelper
    Test-GeneratedRelay $withDns

    Assert-RelayRefused 'no main app' @{ Weixin=@() } @{}
    Assert-RelayRefused 'multiple main apps' @{ Weixin=@($mainPath, 'C:\Other\Weixin.exe') } @{}
    Assert-RelayRefused 'no helper' @{ WeChatAppEx=@() } $withHelper
    Assert-RelayRefused 'multiple helpers' @{ WeChatAppEx=@($appExPath, 'C:\Other\WeChatAppEx.exe') } $withHelper
    Assert-RelayRefused 'invalid signature' @{ Status='NotTrusted' } $withHelper
    Assert-RelayRefused 'wrong publisher' @{ Publisher='Tencent Technology (Shenzhen) Company Limited Extra' } $withHelper
    Assert-RelayRefused 'DNS without helper' @{} @{ UseAppExIPv4Dns=$true }
    Assert-RelayRefused 'no default route' @{ Interfaces=@() } $withDns
    Assert-RelayRefused 'multiple default interfaces' @{ Interfaces=@(17,18) } $withDns
    Assert-RelayRefused 'no eligible address' @{ Addresses=@([pscustomobject]@{ IPAddress='192.0.2.65'; PrefixLength=26; SkipAsSource=$true }) } $withDns
    Assert-RelayRefused 'multiple addresses' @{ Addresses=@(
        [pscustomobject]@{ IPAddress='192.0.2.65'; PrefixLength=26; SkipAsSource=$false }
        [pscustomobject]@{ IPAddress='192.0.2.67'; PrefixLength=26; SkipAsSource=$false }
    ) } $withDns
    Assert-RelayRefused 'no DNS' @{ Servers=@() } $withDns
    Assert-RelayRefused 'multiple DNS servers' @{ Servers=@('192.0.2.66','192.0.2.67') } $withDns
    Assert-RelayRefused 'loopback resolver' @{ Servers=@('127.0.0.1') } $withDns
    Assert-RelayRefused 'IPv6 resolver' @{ Servers=@('2001:db8::53') } $withDns
    Assert-RelayRefused 'unspecified address' @{ Servers=@('0.0.0.0') } $withDns
    Assert-RelayRefused 'match-all subnet' @{ Addresses=@([pscustomobject]@{ IPAddress='192.0.2.65'; PrefixLength=0; SkipAsSource=$false }) } $withDns
    Write-Output 'Relay tests passed.'
} finally {
    foreach ($item in @($template, $local, $program)) {
        if ([IO.File]::Exists($item)) { [IO.File]::Delete($item) }
    }
    [IO.Directory]::Delete($example, $false)
    [IO.Directory]::Delete($stage, $false)
}
