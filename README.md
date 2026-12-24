# Jellyfin Provider Lookup

English · [简体中文](README.zh-CN.md)

Find library items by an exact external ID in one request. Provider Lookup supports IMDb, TMDb, TVDb, MusicBrainz and other sources stored in Jellyfin's `ProviderIds`.

## Installation

Built for **Jellyfin Server 12.4.0**. No plugin configuration is required.

- **Manual installation** — Extract the release ZIP or the locally built `ProviderLookup.zip`. Place `Jellyfin.Plugin.ProviderLookup.dll` in `plugins/ProviderLookup/` under the Jellyfin data directory and restart Jellyfin.
- **Plugin catalog** — After the first release, open **Dashboard → Plugins → Repositories** and add **Provider Lookup** with the URL below. Save, search for **Provider Lookup** in **Plugins → Catalog**, install it and restart Jellyfin.

  ```text
  https://raw.githubusercontent.com/seancheung/jellyfin-plugin-provider-lookup/manifest/manifest.json
  ```

**Recovering from 0.1.0** — If the Plugins page fails to open or Jellyfin disabled Provider Lookup, stop Jellyfin and move the old folder containing `Jellyfin.Plugin.ProviderLookup.dll` outside `plugins` as a backup. Extract the DLL from 0.1.1 or later into a fresh `plugins/ProviderLookup/` folder and start Jellyfin. Leave the old `meta.json` in the backup because it may retain the failure status.

## Lookup

```http
GET /ProviderLookup/{provider}/{id}
Authorization: MediaBrowser Token="<token>"
```

A Jellyfin API key searches the entire library. A session token limits results to items the signed-in user can access. Send the token in the request header.

```sh
curl -H "Authorization: MediaBrowser Token=\"$JELLYFIN_TOKEN\"" \
  "$JELLYFIN_URL/ProviderLookup/Imdb/tt0111161"
```

| Request | Matches |
| --- | --- |
| `/ProviderLookup/Imdb/tt0111161` | All items with this IMDb ID |
| `/ProviderLookup/Tmdb/278?IncludeItemTypes=Movie` | Movies only |
| `/ProviderLookup/Tvdb/81189?IncludeItemTypes=Series,Episode` | Series and episodes only |
| `/ProviderLookup/MusicBrainzAlbum/{mbid}` | Items with this MusicBrainz album ID |

- `provider` is a key from Jellyfin's `ProviderIds`. Built-in provider names are case-insensitive. Use the stored spelling for custom keys. Supply the exact `id`, preserving case and leading zeros. URL-encode each path segment separately.
- `IncludeItemTypes` accepts a comma-separated list of Jellyfin item types. Omit it to search all types. A movie and a series can share a numeric ID from the same provider.
- The response uses Jellyfin's standard `QueryResult<BaseItemDto>` format. Check `TotalRecordCount > 0` for a match. This example shows a subset of the fields.

```json
{
  "Items": [
    {
      "Id": "ba0b112b4c3d4871a4a98cf81ca08447",
      "Name": "The Shawshank Redemption",
      "Type": "Movie",
      "ProductionYear": 1994,
      "ProviderIds": { "Imdb": "tt0111161", "Tmdb": "278" }
    }
  ],
  "TotalRecordCount": 1,
  "StartIndex": 0
}
```

Only direct matches are returned. An episode ID returns the episode itself. Clients can use its existing `SeriesId`, `SeasonId` or `ParentId` in subsequent Jellyfin API calls.

If no visible items match, the API returns HTTP 200 with an empty `Items` array and a `TotalRecordCount` of `0`. IDs rejected by Jellyfin's format checks and invalid item types return HTTP 400. Authentication and authorization failures return HTTP 401 or 403.

<details>
<summary>Development and releases</summary>

### Build and test

Use PowerShell 7 and Docker running Linux containers. The build script runs the unit tests in a .NET 10 SDK container and produces `dist/Jellyfin.Plugin.ProviderLookup.dll` and `ProviderLookup.zip`.

```powershell
./build.ps1
./Tests/smoke.ps1
```

The smoke test starts an isolated Jellyfin instance on a loopback port and checks the plugin list on first start and after a restart. It checks OpenAPI registration and uses synthetic media to test exact matches, ID collisions, type filters and user permissions. The test removes the container and its data volumes by default.

### Publish

Push the source to GitHub, then tag the release commit.

```sh
git tag v0.1.0
git push origin v0.1.0
```

The [release workflow](.github/workflows/release.yml) accepts stable `vMAJOR.MINOR.PATCH` tags. For example, `v0.1.0` sets the assembly and catalog version to `0.1.0.0`. The Jellyfin.Controller dependency determines `targetAbi`.

GitHub Actions runs the tests, builds the ZIP, creates a GitHub Release and checksums the published ZIP. Reruns reuse the existing asset. Use a new tag for a changed package.

The first release creates a separate `manifest` branch. The workflow combines the [catalog template](manifest.template.json) with the version history in `manifest.json` at the root of that branch. Jellyfin needs anonymous access to the catalog and ZIP. The built-in `GITHUB_TOKEN` needs write access to releases and the `manifest` branch.

</details>
