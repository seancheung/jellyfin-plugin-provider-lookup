#Requires -Version 7.0
# Run only against the isolated Compose project created by this test.
param([switch]$Keep)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$project = 'lookup-' + [guid]::NewGuid().ToString('N').Substring(0, 10)
$compose = @('compose', '-f', "$root/compose.yaml", '-p', $project)
if (!(Test-Path -LiteralPath "$root/dist/Jellyfin.Plugin.ProviderLookup.dll" -PathType Leaf)) {
    throw 'Run ./build.ps1 first'
}

$media = Join-Path $root '.test/media'
$film = Join-Path $media 'movies/Test Film (2026)'
$series = Join-Path $media 'shows/Test Series (2026)'
$season = Join-Path $series 'Season 01'
New-Item -ItemType Directory -Force -Path $film, $season | Out-Null
docker run --rm --network none --mount "type=bind,source=$film,target=/fixtures" --entrypoint /usr/lib/jellyfin-ffmpeg/ffmpeg jellyfin/jellyfin:12.4 -v error -y -f lavfi -i 'color=c=blue:s=320x180:r=1' -t 180 -c:v mpeg4 '/fixtures/Test Film (2026).mkv'
if ($LASTEXITCODE) { throw 'ffmpeg failed' }
'<movie><title>Test Film</title><year>2026</year><imdbid>tt0000001</imdbid><tmdbid>123</tmdbid><uniqueid type="TestCatalog">AbC:42</uniqueid></movie>' | Set-Content -LiteralPath "$film/Test Film (2026).nfo"
'<tvshow><title>Test Series</title><imdbid>tt0000002</imdbid><tmdbid>123</tmdbid><uniqueid type="TestCatalog:AbC">42</uniqueid></tvshow>' | Set-Content -LiteralPath "$series/tvshow.nfo"
'<season><seasonnumber>1</seasonnumber><uniqueid type="Tvdb">123</uniqueid></season>' | Set-Content -LiteralPath "$season/season.nfo"
Copy-Item -LiteralPath "$film/Test Film (2026).mkv" -Destination "$season/S01E01.mkv" -Force
'<episodedetails><title>Pilot</title><season>1</season><episode>1</episode><imdbid>tt0000003</imdbid></episodedetails>' | Set-Content -LiteralPath "$season/S01E01.nfo"

function Invoke-TestApi($route, $body = $null, $authHeaders = $headers) {
    $options = @{Uri="$url/$route"; Headers=$authHeaders; TimeoutSec=15}
    if ($null -ne $body) {
        $options.Method = 'Post'
        $options.ContentType = 'application/json'
        $options.Body = ConvertTo-Json -InputObject $body -Depth 10 -Compress
    }
    Invoke-RestMethod @options
}

function Assert-Status($query, [int[]]$expected, $authHeaders) {
    $response = Invoke-WebRequest "$url/ProviderLookup/$query" -Headers $authHeaders -SkipHttpErrorCheck -TimeoutSec 15
    if ($response.StatusCode -notin $expected) { throw "$query returned $($response.StatusCode), expected $expected" }
    Write-Output "PASS $query HTTP $($response.StatusCode)"
}

function Assert-Lookup($query, [object[]]$expected = @()) {
    $result = Invoke-TestApi "ProviderLookup/$query"
    $fields = ($result.PSObject.Properties.Name | Sort-Object) -join ','
    if ($fields -cne 'Items,StartIndex,TotalRecordCount' -or
        $result.Items -isnot [array] -or $result.Items.Count -ne $expected.Count -or
        $result.TotalRecordCount -ne $expected.Count -or $result.StartIndex -ne 0) {
        throw "Unexpected response for $query $(ConvertTo-Json $result -Depth 4)"
    }
    $provider, $value = $query.Split('?')[0].Split('/')
    foreach ($reference in $expected) {
        $item = $result.Items | Where-Object Id -eq $reference.Id
        if ($item.ServerId -ne $info.Id -or $item.ProviderIds.$provider -cne $value) {
            throw "Missing $($reference.Type) or incorrect server/provider IDs for $query"
        }
        if ($item.Path -or $item.UserData) { throw "Unexpected media path or user data for $query" }
        foreach ($field in 'Type','Name','ProductionYear','SeriesId','SeasonId','IndexNumber','ParentIndexNumber') {
            if ($null -ne $reference.$field -and $item.$field -cne $reference.$field) {
                throw "$query returned $field=$($item.$field), expected $($reference.$field)"
            }
        }
    }
    Write-Output "PASS $query ($($result.TotalRecordCount) matches)"
}

function Wait-TestServer {
    $hostport = docker @compose port jellyfin 8096
    if ($LASTEXITCODE -or $hostport -notmatch '^127\.0\.0\.1:\d+$') { throw 'Expected a private test address' }
    $url = "http://$hostport"
    foreach ($attempt in 1..45) {
        try {
            if ((Invoke-TestApi 'health') -eq 'Healthy' -and (Invoke-TestApi 'System/Info/Public').Id) { return $url }
        } catch {}
        Start-Sleep 1
    }
    throw "Jellyfin did not start at $url"
}

function Assert-PluginList {
    $version = [Reflection.AssemblyName]::GetAssemblyName("$root/dist/Jellyfin.Plugin.ProviderLookup.dll").Version.ToString()
    try {
        $plugins = Invoke-TestApi 'Plugins'
    } catch {
        docker @compose logs jellyfin | Select-String 'BasePlugin\.|ProviderLookup|Provider Lookup|/Plugins"'
        throw
    }
    $plugin = @($plugins | Where-Object Name -eq 'Provider Lookup')
    if ($plugin.Count -ne 1 -or [guid]$plugin[0].Id -ne [guid]'64705d57-430e-46d4-970d-cc85cf32b838' -or
        $plugin[0].Version -ne $version -or $plugin[0].Status -ne 'Active' -or !$plugin[0].CanUninstall) {
        throw "Unexpected Provider Lookup entry in GET /Plugins: $(ConvertTo-Json $plugin)"
    }
    Write-Output "PASS GET /Plugins lists Provider Lookup $version as active and uninstallable"
}

try {
    docker @compose up -d
    if ($LASTEXITCODE) { throw 'Compose start failed' }
    $headers = @{Authorization='MediaBrowser Client="Smoke", Device="Test", DeviceId="lookup-test", Version="1.0"'}
    $url = Wait-TestServer
    Write-Output "Test project $project at $url"
    $info = Invoke-TestApi 'System/Info/Public'
    if (!$info.Id -or $info.StartupWizardCompleted) { throw 'Expected a fresh Jellyfin instance' }
    Write-Output "Jellyfin $($info.Version)"
    $null = Invoke-TestApi 'Startup/User'
    $password = [guid]::NewGuid().ToString('N')
    $null = Invoke-TestApi 'Startup/User' @{Name='tester';Password=$password}
    $null = Invoke-TestApi 'Startup/Complete' @{}
    Assert-Status 'Imdb/tt0000001' @(401,403) @{}
    $schema = Invoke-TestApi 'api-docs/openapi.json'
    if ($schema.paths.'/ProviderLookup/{provider}/{id}'.get.operationId -ne 'GetItemsByProviderId') {
        throw 'Lookup missing from the Jellyfin OpenAPI document'
    }
    Write-Output 'PASS Jellyfin OpenAPI registration'
    $admin = Invoke-TestApi 'Users/AuthenticateByName' @{Username='tester';Pw=$password}
    $headers.Authorization += ', Token="' + $admin.AccessToken + '"'
    Assert-PluginList
    docker @compose restart jellyfin
    if ($LASTEXITCODE) { throw 'Jellyfin restart failed' }
    $url = Wait-TestServer
    Assert-PluginList
    $null = Invoke-TestApi 'Auth/Keys?app=lookup-test' @{}
    $key = (Invoke-TestApi 'Auth/Keys').Items | Where-Object AppName -eq 'lookup-test'
    if (!$key.AccessToken) { throw 'Missing test API key' }

    $libraries = @{movies=@('Movie');tvshows=@('Series','Season','Episode')}
    foreach ($type in $libraries.Keys) {
        $folder = if ($type -eq 'movies') { 'movies' } else { 'shows' }
        $options = @{
            PathInfos = @(@{Path="/media/$folder"})
            EnableRealtimeMonitor = $false
            TypeOptions = @(foreach ($name in $libraries[$type]) {
                @{Type=$name;MetadataFetchers=@();ImageFetchers=@()}
            })
        }
        $null = Invoke-TestApi "Library/VirtualFolders?name=$folder&collectionType=$type&paths=%2Fmedia%2F$folder&refreshLibrary=false" @{LibraryOptions=$options}
    }
    $null = Invoke-TestApi 'Library/Refresh' @{}
    foreach ($attempt in 1..45) {
        Start-Sleep 1
        $items = (Invoke-TestApi "Items?Recursive=true&IncludeItemTypes=Movie,Series,Season,Episode&Fields=ProviderIds&UserId=$($admin.User.Id)").Items
        $movie = $items | Where-Object Type -eq 'Movie'
        $show = $items | Where-Object Type -eq 'Series'
        $seasonItem = $items | Where-Object Type -eq 'Season'
        $episode = $items | Where-Object Type -eq 'Episode'
        $ready = $movie.ProviderIds.TestCatalog -ceq 'AbC:42' -and $show.ProviderIds.Tmdb -eq '123' -and
            $seasonItem.ProviderIds.Tvdb -eq '123' -and $episode.ProviderIds.Imdb -eq 'tt0000003'
        if ($ready) { break }
    }
    if (!$ready) {
        $items | Select-Object Name,Type,ProviderIds | Format-Table
        throw 'Missing fixture metadata'
    }

    $movies = (Invoke-TestApi 'Library/VirtualFolders') | Where-Object Name -eq 'movies'
    if (!$movies.ItemId) { throw 'Missing movies library ID' }
    $viewer = Invoke-TestApi 'Users/New' @{Name='viewer';Password=$password}
    $viewer.Policy.EnableAllFolders = $false
    $viewer.Policy.EnabledFolders = @($movies.ItemId)
    $null = Invoke-TestApi "Users/$($viewer.Id)/Policy" $viewer.Policy
    $viewerHeaders = @{Authorization='MediaBrowser Client="Smoke", Device="Test", DeviceId="lookup-viewer", Version="1.0"'}
    $session = Invoke-TestApi 'Users/AuthenticateByName' @{Username='viewer';Pw=$password} $viewerHeaders

    Write-Output 'Administrator'
    Assert-Lookup 'Tmdb/123' @($movie, $show)
    Write-Output 'API key'
    $headers = @{Authorization='MediaBrowser Token="' + $key.AccessToken + '"'}
    Assert-Lookup 'IMDB/tt0000001' $movie
    Assert-Lookup 'Imdb/tt0000002' $show
    Assert-Lookup 'Imdb/tt0000003' $episode
    Assert-Lookup 'Tvdb/123' $seasonItem
    Assert-Lookup 'Tmdb/123' @($movie, $show)
    Assert-Lookup 'Tmdb/123?IncludeItemTypes=Movie,Series' @($movie, $show)
    Assert-Lookup 'Tmdb/123?IncludeItemTypes=Movie' $movie
    Assert-Lookup 'Tmdb/123?IncludeItemTypes=Series' $show
    Assert-Lookup 'Tmdb/123?IncludeItemTypes=Season'
    Assert-Lookup 'TestCatalog/AbC:42' $movie
    Assert-Lookup 'TestCatalog:AbC/42' $show
    Assert-Lookup 'TestCatalog/abc:42'
    Assert-Lookup 'Unknown/123'
    Assert-Lookup 'Imdb/tt9999999'
    Assert-Status 'Imdb/invalid' 400 $headers
    Assert-Status 'Tmdb/tt0000001' 400 $headers
    Assert-Status 'Tmdb/123?IncludeItemTypes=Movie,Bogus' 400 $headers

    Write-Output 'Viewer with access to the movies library only'
    $headers = @{Authorization='MediaBrowser Token="' + $session.AccessToken + '"'}
    Assert-Lookup 'Tmdb/123' $movie
    Assert-Lookup 'Imdb/tt0000001' $movie
    Assert-Lookup 'Imdb/tt0000002'
    Assert-Lookup 'Imdb/tt0000003'
    Assert-Lookup 'Tvdb/123'
} finally {
    if (!$Keep) {
        docker @compose down -v
        if ($LASTEXITCODE) { throw "Failed to clean up $project" }
    }
}
