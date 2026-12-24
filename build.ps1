#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$sdk = @(
    'run', '--rm', '--mount', "type=bind,source=$PSScriptRoot,target=/src",
    '-v', 'jf-provider-lookup-nuget:/root/.nuget/packages', '-w', '/src',
    'mcr.microsoft.com/dotnet/sdk:10.0', 'dotnet'
)
docker @sdk run --project Tests -c Release
if ($LASTEXITCODE) { throw 'Plugin tests failed' }
docker @sdk publish Jellyfin.Plugin.ProviderLookup -c Release --no-restore -o /src/dist
if ($LASTEXITCODE) { throw 'Plugin build failed' }
Compress-Archive -LiteralPath "$PSScriptRoot/dist/Jellyfin.Plugin.ProviderLookup.dll" -DestinationPath "$PSScriptRoot/ProviderLookup.zip" -Force
