using Jellyfin.Data.Enums;
using Jellyfin.Plugin.ProviderLookup;
using MediaBrowser.Model.Querying;

static void Check(bool condition, string name)
{
    if (!condition) throw new Exception(name);
    Console.WriteLine("PASS " + name);
}

var plugin = new Plugin();
var assembly = typeof(Plugin).Assembly;
var info = plugin.GetPluginInfo();
Check(plugin.AssemblyFilePath == assembly.Location && plugin.DataFolderPath == Path.GetDirectoryName(assembly.Location),
    "plugin assembly and data paths");
Check(info.Version == assembly.GetName().Version && info.Id == plugin.Id && info.Name == plugin.Name,
    "plugin catalog entry uses the assembly version and plugin identity");

foreach (var (provider, id, key, value) in new[]
{
    ("IMDb", "tt0111161", "Imdb", "tt0111161"),
    ("imdb", "nm0000001", "Imdb", "nm0000001"),
    ("TMDB", "278", "Tmdb", "278"),
    ("tvdb", "81189", "Tvdb", "81189"),
    ("musicbrainzalbum", "19c1e7d0-47cb-4fe9-b1f8-7f07e51ab7b8", "MusicBrainzAlbum", "19c1e7d0-47cb-4fe9-b1f8-7f07e51ab7b8"),
    ("My.Provider", "AbC:001-xyz", "My.Provider", "AbC:001-xyz"),
    ("My.Provider:Books", "123", "My.Provider:Books", "123")
})
{
    var query = ProviderQuery.Create(provider, id, null)!;
    Check(query.HasAnyProviderId?.Count == 1 && query.HasAnyProviderId.Single().Key == key && query.HasAnyProviderId[key] == value
        && query.IncludeItemTypes.Length == 0 && query.Recursive && !query.GroupByPresentationUniqueKey,
        $"exact provider filter {provider}/{id} across item types");
}

var scoped = ProviderQuery.Create("Tmdb", "123", "movie, Series")!;
Check(scoped.IncludeItemTypes.SequenceEqual([BaseItemKind.Movie, BaseItemKind.Series]), "comma-separated type filter");
Check(scoped.DtoOptions.ContainsField(ItemFields.ProviderIds) && scoped.DtoOptions.ContainsField(ItemFields.ParentId)
    && !scoped.DtoOptions.ContainsField(ItemFields.Path) && !scoped.DtoOptions.EnableUserData, "response fields");

foreach (var (provider, id, types) in new[]
{
    ("", "123", ""), ("Imdb", "", ""), ("Imdb", " ", ""),
    ("Imdb", "invalid", ""), ("Tmdb", "tt1234567", ""), ("MusicBrainzAlbum", "xyz", ""),
    ("My=Key", "123", ""), ("Catalog", "12\n3", ""), ("Tmdb", "123", "Movie,UnknownKind"), ("Tmdb", "123", "1"),
    ("Tmdb", "123", "Movie,")
})
    Check(ProviderQuery.Create(provider, id, types) is null, $"reject invalid input {provider}/{id.Replace("\n", "\\n")} [{types}]");
