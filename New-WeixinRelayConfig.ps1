# Creates a local JSON file only. Does not launch anything or change Windows settings.
[CmdletBinding()]
param(
    [ValidateRange(1024,65535)][int]$Port = 38128,
    [switch]$IncludeWeChatAppEx,
    [switch]$UseAppExIPv4Dns
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Get-RelayPathPattern([string]$Name) {
    $programs = @(Get-Process -Name $Name -ErrorAction SilentlyContinue |
        Where-Object { $_.Path } | Select-Object -ExpandProperty Path -Unique)
    if ($programs.Count -ne 1) {
        throw "Expected one running $Name.exe path. Open Weixin and, for WeChatAppEx, an Official Account article."
    }
    $file = Get-Item -LiteralPath $programs[0] -ErrorAction Stop
    if ($file.PSIsContainer -or $file.Name -ine "$Name.exe" -or $file.FullName -notmatch '^[A-Za-z]:\\') {
        throw "Expected a local drive path ending in $Name.exe."
    }
    if ($Name -eq 'WeChatAppEx') {
        $sig = Get-AuthenticodeSignature -LiteralPath $file.FullName -ErrorAction Stop
        $simpleName = [System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName
        if ($sig.Status -ne 'Valid' -or !$sig.SignerCertificate -or
            $sig.SignerCertificate.GetNameInfo($simpleName, $false) -ne 'Tencent Technology (Shenzhen) Company Limited') {
            throw 'A valid Tencent signature is required for WeChatAppEx.exe.'
        }
    }
    # Quote the full Windows path for Go regexp, splitting embedded \E (e.g. \Example).
    $literal = $file.FullName.Replace('\E','\E\\E\Q')
    return '(?i)^\Q' + $literal + '\E$'
}

function Get-RelayIPv4Network {
    # Fail closed on ambiguous network settings. Never choose a public fallback resolver.
    $interfaces = @(Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -PolicyStore ActiveStore -ErrorAction Stop |
        Select-Object -ExpandProperty InterfaceIndex -Unique)
    if ($interfaces.Count -ne 1) { throw 'Expected one IPv4 default interface.' }
    $addresses = @(Get-NetIPAddress -InterfaceIndex $interfaces[0] -AddressFamily IPv4 -AddressState Preferred -ErrorAction Stop |
        Where-Object { -not $_.SkipAsSource })
    $servers = @(Get-DnsClientServerAddress -InterfaceIndex $interfaces[0] -AddressFamily IPv4 -ErrorAction Stop |
        Select-Object -ExpandProperty ServerAddresses | Sort-Object -Unique)
    if ($addresses.Count -ne 1 -or $servers.Count -ne 1) {
        throw 'Expected one preferred IPv4 source address and one distinct IPv4 DNS server.'
    }
    foreach ($value in @($addresses[0].IPAddress, $servers[0])) {
        $ip = $null
        if (![ipaddress]::TryParse($value, [ref]$ip) -or $ip.AddressFamily -ne 'InterNetwork' -or
            $ip.ToString() -ne $value -or $ip.GetAddressBytes()[0] -in @(0,127) -or $ip.GetAddressBytes()[0] -ge 224) {
            throw 'Expected unicast IPv4 addresses, excluding loopback.'
        }
    }
    $prefix = [int]$addresses[0].PrefixLength
    if ($prefix -lt 1 -or $prefix -gt 32) { throw 'Invalid IPv4 subnet prefix.' }
    $bytes = ([ipaddress]$addresses[0].IPAddress).GetAddressBytes()
    for ($i = 0; $i -lt 4; $i++) {
        $bits = [Math]::Min(8, [Math]::Max(0, $prefix - 8 * $i))
        $bytes[$i] = $bytes[$i] -band (255 -shl (8 - $bits))
    }
    return @{ Subnet = ($bytes -join '.') + '/' + $prefix; Server = $servers[0] }
}

if ($UseAppExIPv4Dns -and !$IncludeWeChatAppEx) {
    throw '-UseAppExIPv4Dns requires -IncludeWeChatAppEx.'
}
$template = Join-Path $PSScriptRoot 'examples\sing-box.example.json'
$out = Join-Path $PSScriptRoot 'relay.local.json'
$config = Get-Content -LiteralPath $template -Raw -Encoding UTF8 | ConvertFrom-Json
$config.inbounds[0].listen_port = $Port
$paths = @(Get-RelayPathPattern 'Weixin')
if ($IncludeWeChatAppEx) {
    $helper = Get-RelayPathPattern 'WeChatAppEx'
    $paths += $helper
} else {
    Write-Warning 'Main process only. Official Account pages may fail. See docs/official-accounts.en.md for -IncludeWeChatAppEx.'
}
$config.route.rules[0].process_path_regex = $paths
if ($UseAppExIPv4Dns) {
    $network = Get-RelayIPv4Network
    $config.dns.servers += [pscustomobject]@{ type = 'udp'; tag = 'appEx4'; server = $network.Server }
    $dnsRule = [pscustomobject]@{
        process_path_regex = @($helper)
        default_interface_address = @($network.Subnet)
        action = 'route'
        server = 'appEx4'
    }
    $config.dns | Add-Member -NotePropertyName rules -NotePropertyValue @($dnsRule)
    $config.dns | Add-Member -NotePropertyName final -NotePropertyValue 'local4'
    # A pinned resolve server bypasses DNS routing, including the helper-only rule.
    $resolve = @($config.route.rules | Where-Object { $_.action -eq 'resolve' })
    if ($resolve.Count -ne 1 -or $resolve[0].server -ne 'local4') { throw 'Unexpected resolve rule in template.' }
    $resolve[0].PSObject.Properties.Remove('server')
    Write-Warning 'Review the saved subnet and IPv4 DNS server. Other networks can use the same subnet.'
}
$bytes = [Text.Encoding]::UTF8.GetBytes(($config | ConvertTo-Json -Depth 16))
# CreateNew refuses to overwrite an existing private configuration.
$stream = [IO.File]::Open($out, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
Write-Output "Created relay.local.json for 127.0.0.1:$Port. Review it locally before use."
