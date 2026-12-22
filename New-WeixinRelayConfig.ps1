# Creates a local JSON file only. Does not launch anything or change Windows settings.
[CmdletBinding()]
param(
    [ValidateRange(1024,65535)][int]$Port = 38128
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$programs = @(Get-Process -Name Weixin -ErrorAction SilentlyContinue |
    Where-Object { $_.Path } | Select-Object -ExpandProperty Path -Unique)
if ($programs.Count -ne 1) {
    throw 'Start Weixin first. Exactly one distinct Weixin.exe path is required.'
}
$file = Get-Item -LiteralPath $programs[0] -ErrorAction Stop
if ($file.PSIsContainer -or $file.Name -ine 'Weixin.exe' -or $file.FullName -notmatch '^[A-Za-z]:\\') {
    throw 'Expected a local drive path ending in Weixin.exe.'
}
$template = Join-Path $PSScriptRoot 'examples\sing-box.example.json'
$out = Join-Path $PSScriptRoot 'relay.local.json'
$config = Get-Content -LiteralPath $template -Raw -Encoding UTF8 | ConvertFrom-Json
$config.inbounds[0].listen_port = $Port
# Quote the full Windows path as a single literal for Go's regexp engine.
# Split embedded \E sequences, e.g. a folder named \Example.
$literal = $file.FullName.Replace('\E','\E\\E\Q')
$config.route.rules[0].process_path_regex = @('(?i)^\Q' + $literal + '\E$')
$bytes = [Text.Encoding]::UTF8.GetBytes(($config | ConvertTo-Json -Depth 16))
# CreateNew refuses to overwrite an existing private configuration.
$stream = [IO.File]::Open($out, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
Write-Output "Created relay.local.json for 127.0.0.1:$Port. Review it locally before use."
