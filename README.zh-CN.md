# Jellyfin Provider Lookup

[English](README.md) · 简体中文

用一个外部 ID 精确查询 Jellyfin 媒体库，返回所有直接匹配的条目。支持 IMDb、TMDb、TVDb、MusicBrainz 以及其他插件写入 `ProviderIds` 的来源。

## 安装

适用于 **Jellyfin Server 12.4.0**，无需额外配置。

- **手动安装** — 解压发行包或本地构建的 `ProviderLookup.zip`，将 `Jellyfin.Plugin.ProviderLookup.dll` 放到 Jellyfin 数据目录下的 `plugins/ProviderLookup/`，重启 Jellyfin。
- **插件目录安装** — 首次发布后，进入 **管理后台 → 插件 → 存储库**，添加名为 **Provider Lookup** 的仓库，地址如下。保存后在 **插件 → 目录** 中搜索 **Provider Lookup**，安装并重启 Jellyfin。

  ```text
  https://raw.githubusercontent.com/seancheung/jellyfin-plugin-provider-lookup/manifest/manifest.json
  ```

**从 0.1.0 恢复** — 如果插件页打不开或 Provider Lookup 已被禁用，请停止 Jellyfin，把包含 `Jellyfin.Plugin.ProviderLookup.dll` 的旧插件目录整个移到 `plugins` 之外备份。将 0.1.1 或更高版本的 DLL 解压到新建的 `plugins/ProviderLookup/`，再启动 Jellyfin。旧目录中的 `meta.json` 可能记录了故障状态，请勿沿用。

## 查询

```http
GET /ProviderLookup/{provider}/{id}
Authorization: MediaBrowser Token="<token>"
```

使用 Jellyfin API Key 可查询全库。使用用户会话令牌时，查询遵循该用户的媒体库访问权限。请将令牌放在请求头中。

```sh
curl -H "Authorization: MediaBrowser Token=\"$JELLYFIN_TOKEN\"" \
  "$JELLYFIN_URL/ProviderLookup/Imdb/tt0111161"
```

| 请求 | 查询范围 |
| --- | --- |
| `/ProviderLookup/Imdb/tt0111161` | 具有该 IMDb ID 的所有条目 |
| `/ProviderLookup/Tmdb/278?IncludeItemTypes=Movie` | 仅电影 |
| `/ProviderLookup/Tvdb/81189?IncludeItemTypes=Series,Episode` | 仅剧集和单集 |
| `/ProviderLookup/MusicBrainzAlbum/{mbid}` | 具有该 MusicBrainz 专辑 ID 的条目 |

- `provider` 是 Jellyfin `ProviderIds` 中的键。内置来源名不区分大小写，自定义来源名请按存储时的大小写填写。`id` 按原值精确匹配，请保留大小写和前导零。两个路径参数应分别进行 URL 编码。
- `IncludeItemTypes` 可选，接受逗号分隔的 Jellyfin 条目类型。省略时查询所有类型。同一来源的数字 ID 可能同时对应电影和剧集。
- 响应使用 Jellyfin 标准的 `QueryResult<BaseItemDto>` 格式。可通过 `TotalRecordCount > 0` 判断是否命中。以下示例仅展示部分字段。

```json
{
  "Items": [
    {
      "Id": "ba0b112b4c3d4871a4a98cf81ca08447",
      "Name": "肖申克的救赎",
      "Type": "Movie",
      "ProductionYear": 1994,
      "ProviderIds": { "Imdb": "tt0111161", "Tmdb": "278" }
    }
  ],
  "TotalRecordCount": 1,
  "StartIndex": 0
}
```

命中单集时，返回该单集本身。可使用条目已有的 `SeriesId`、`SeasonId` 或 `ParentId` 继续调用 Jellyfin API 获取关联条目。

找不到可见条目时返回 HTTP 200，`Items` 为空数组，`TotalRecordCount` 为 `0`。未通过 Jellyfin 格式校验的 ID 或无效条目类型返回 HTTP 400。未登录或无权访问接口时返回 HTTP 401 或 403。

<details>
<summary>开发与发布</summary>

### 构建与测试

在 PowerShell 7 中使用 Docker 的 Linux 容器引擎。构建脚本通过 .NET 10 SDK 容器执行单元测试，生成 `dist/Jellyfin.Plugin.ProviderLookup.dll` 和 `ProviderLookup.zip`。

```powershell
./build.ps1
./Tests/smoke.ps1
```

冒烟测试在本机回环地址启动隔离的 Jellyfin 实例，检查首次启动和重启后的插件列表，并用合成媒体验证 OpenAPI 注册、直接命中、同号多项、类型筛选和用户权限。默认在结束时删除测试容器及其数据卷。

### 发布

将源码推送至 GitHub 后，在发布提交上创建并推送稳定版本标签。

```sh
git tag v0.1.0
git push origin v0.1.0
```

[发布工作流](.github/workflows/release.yml)接受 `v主版本.次版本.修订号`。标签 `v0.1.0` 对应程序集和清单版本 `0.1.0.0`。`targetAbi` 来自项目引用的 Jellyfin.Controller 版本。

GitHub Actions 测试并构建 ZIP，创建 GitHub Release，再从已发布的 ZIP 计算校验值。重跑同一标签会复用已有安装包，更新安装包需使用新标签。

首次发布会创建独立的 `manifest` 分支。工作流根据[清单模板](manifest.template.json)和版本历史更新该分支根目录的 `manifest.json`。Jellyfin 需要匿名读取清单和发行包的权限。工作流使用内置 `GITHUB_TOKEN` 写入 Release 和 `manifest` 分支。

</details>
