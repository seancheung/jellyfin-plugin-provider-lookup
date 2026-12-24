# Generate the catalog from the actual release asset. Never execute a downloaded assembly.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Tag,
    [Parameter(Mandatory)][string]$Repository,
    [Parameter(Mandatory)][string]$Package,
    [Parameter(Mandatory)][string]$Manifest,
    [Parameter(Mandatory)][DateTimeOffset]$PublishedAt,
    [string]$Changelog = ''
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ($Tag -cnotmatch '^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$') {
    throw "Expected a stable vMAJOR.MINOR.PATCH tag, got $Tag"
}
$version = ([version]($Tag.Substring(1) + '.0')).ToString()
$asset = "Jellyfin.Plugin.ProviderLookup-$Tag.zip"
if ([IO.Path]::GetFileName($Package) -cne $asset) { throw "Expected $asset" }
if ($Repository -notmatch '^[\w.-]+/[\w.-]+$') { throw 'Invalid GitHub repository name' }

$root = Split-Path $PSScriptRoot
$template = Get-Content -Raw -LiteralPath "$root/manifest.template.json" | ConvertFrom-Json -NoEnumerate
$plugin = $template[0]
$project = "$root/Jellyfin.Plugin.ProviderLookup"
[xml]$csproj = Get-Content -Raw -LiteralPath "$project/Jellyfin.Plugin.ProviderLookup.csproj"
$controller = $csproj.SelectSingleNode('//PackageReference[@Include="Jellyfin.Controller"]')
$abi = ([version]($controller.Version.Trim('[', ']') + '.0')).ToString()
$source = Get-Content -Raw -LiteralPath "$project/Plugin.cs"
if (!$source.Contains('new("' + $plugin.guid + '")') -or !$source.Contains('Name => "' + $plugin.name + '"')) {
    throw 'Plugin name or GUID does not match Plugin.cs'
}

$zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $Package).Path)
$temp = [IO.Path]::GetTempFileName()
try {
    $dll = $zip.GetEntry('Jellyfin.Plugin.ProviderLookup.dll')
    if (!$dll -or $zip.Entries.Count -ne 1) { throw 'Expected only the plugin DLL at the ZIP root' }
    [IO.Compression.ZipFileExtensions]::ExtractToFile($dll, $temp, $true)
    $assembly = [Reflection.AssemblyName]::GetAssemblyName($temp)
    if ($assembly.Name -cne 'Jellyfin.Plugin.ProviderLookup' -or $assembly.Version.ToString() -ne $version) {
        throw "Package identity does not match $Tag"
    }
} finally {
    $zip.Dispose()
    Remove-Item -LiteralPath $temp
}

$previous = @()
if (Test-Path -LiteralPath $Manifest) {
    $catalog = Get-Content -Raw -LiteralPath $Manifest | ConvertFrom-Json -NoEnumerate
    if ($catalog.Count -ne 1 -or $catalog[0].guid -ne $plugin.guid -or $catalog[0].versions -isnot [array]) {
        throw 'Refusing to replace an unexpected catalog'
    }
    $previous = $catalog[0].versions
}

$entry = [ordered]@{
    version = $version
    targetAbi = $abi
    sourceUrl = "https://github.com/$Repository/releases/download/$Tag/$asset"
    checksum = (Get-FileHash -LiteralPath $Package -Algorithm MD5).Hash.ToLowerInvariant()
    timestamp = $PublishedAt.UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
    changelog = if ($Changelog.Trim()) { $Changelog.Trim() } else { "Provider Lookup $Tag" }
}
$others = @($previous | Where-Object { $_.version -ne $version })
$plugin.versions = @((@($entry) + $others) | Sort-Object { [version]$_.version } -Descending)
$json = ConvertTo-Json -InputObject $template -Depth 10
Set-Content -LiteralPath $Manifest -Value $json -Encoding utf8NoBOM
