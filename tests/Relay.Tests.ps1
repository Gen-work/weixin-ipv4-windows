# Windows PowerShell 5.1. No real app, network connection, or administrator rights required.
param([string]$SingBox)
$ErrorActionPreference = 'Stop'
$source = Split-Path -Parent $PSScriptRoot
$stage = Join-Path ([IO.Path]::GetTempPath()) ('Weixin-config-' + [guid]::NewGuid().ToString('N'))
$example = Join-Path $stage 'examples'
$template = Join-Path $example 'sing-box.example.json'
$program = Join-Path $stage 'New-WeixinRelayConfig.ps1'
$local = Join-Path $stage 'relay.local.json'
$pathForTest = 'C:\Example (x86)\Weixin 4.2\Weixin.exe'
function Assert-RelayTest($Condition, $Message) {
    if (-not $Condition) { throw $Message }
}
New-Item -ItemType Directory -Path $example | Out-Null
try {
    Copy-Item -LiteralPath (Join-Path $source 'New-WeixinRelayConfig.ps1') -Destination $program
    Copy-Item -LiteralPath (Join-Path $source 'examples\sing-box.example.json') -Destination $template
    $fixture = { [pscustomobject]@{Path=$pathForTest} }
    $fileFixture = { [pscustomobject]@{Name='Weixin.exe'; FullName=$pathForTest; PSIsContainer=$false} }
    # Inject fixtures only into an in-memory copy of the configuration generator.
    $code = (Get-Content -LiteralPath $program -Raw).Replace('Get-Process -Name Weixin -ErrorAction SilentlyContinue','& $fixture').Replace('Get-Item -LiteralPath $programs[0] -ErrorAction Stop','& $fileFixture')
    Assert-RelayTest ($code -notmatch 'Get-Process|Get-Item ') 'Fixture injection failed.'
    $generate = [scriptblock]::Create($code.Replace('$PSScriptRoot','$stage'))
    & $generate -Port 38129 | Out-Null
    $data = Get-Content -LiteralPath $local -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-RelayTest ($data.inbounds.Count -eq 1 -and $data.inbounds[0].listen -eq '127.0.0.1' -and $data.inbounds[0].listen_port -eq 38129) 'Wrong listener.'
    Assert-RelayTest ($data.inbounds[0].type -eq 'mixed' -and $data.inbounds[0].set_system_proxy -eq $false) 'System proxy must stay off.'
    $rules = $data.route.rules
    Assert-RelayTest ($data.route.find_process -and $rules[0].invert -and $rules[0].action -eq 'reject') 'Missing process check.'
    Assert-RelayTest ($rules[0].process_path_regex[0] -ceq '(?i)^\QC:\E\\E\Qxample (x86)\Weixin 4.2\Weixin.exe\E$') 'Unexpected path expression.'
    Assert-RelayTest ($rules[1].ip_version -eq 6 -and $rules[1].action -eq 'reject' -and $rules[-1].action -eq 'reject') 'Missing reject rule.'
    Assert-RelayTest ($rules[-2].ip_cidr[0] -eq '0.0.0.0/0' -and $rules[-2].action -eq 'route' -and $data.dns.strategy -eq 'ipv4_only') 'IPv4 policy missing.'
    Assert-RelayTest ($data.outbounds.Count -eq 1 -and $data.outbounds[0].type -eq 'direct' -and $data.outbounds[0].domain_resolver.strategy -eq 'ipv4_only') 'Unexpected outbound.'
    $refused = $false
    try { & $generate | Out-Null } catch [IO.IOException] { $refused = $true }
    Assert-RelayTest $refused 'Existing private config should be preserved.'
    if ($SingBox) {
        foreach ($path in @($template, $local)) {
            & $SingBox check -c $path
            Assert-RelayTest ($LASTEXITCODE -eq 0) 'sing-box check failed.'
        }
    }
    Write-Output 'Relay tests passed.'
} finally {
    foreach ($item in @($template, $local, $program)) {
        if ([IO.File]::Exists($item)) { [IO.File]::Delete($item) }
    }
    [IO.Directory]::Delete($example, $false)
    [IO.Directory]::Delete($stage, $false)
}
