using Jellyfin.Data.Enums;
using MediaBrowser.Controller.Dto;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Providers;
using MediaBrowser.Model.Entities;
using MediaBrowser.Model.Querying;

namespace Jellyfin.Plugin.ProviderLookup;

internal static class ProviderQuery
{
    private static readonly Dictionary<string, BaseItemKind> ItemTypes =
        Enum.GetValues<BaseItemKind>().ToDictionary(type => type.ToString(), StringComparer.OrdinalIgnoreCase);

    public static InternalItemsQuery? Create(string provider, string id, string? includeItemTypes)
    {
        // Use the same validation and key casing as Jellyfin's metadata import.
        var lookup = new ItemLookupInfo();
        if (!lookup.TrySetProviderId(provider, id) || provider.Any(char.IsControl) || id.Any(char.IsControl))
            return null;

        var types = new List<BaseItemKind>();
        if (!string.IsNullOrEmpty(includeItemTypes))
        {
            foreach (var name in includeItemTypes.Split(',', StringSplitOptions.TrimEntries))
            {
                if (!ItemTypes.TryGetValue(name, out var type)) return null;
                types.Add(type);
            }
        }

        return new InternalItemsQuery
        {
            Recursive = true,
            HasAnyProviderId = lookup.ProviderIds,
            IncludeItemTypes = types.ToArray(),
            GroupByPresentationUniqueKey = false,
            DtoOptions = new DtoOptions(false)
            {
                Fields = [ItemFields.ProviderIds, ItemFields.ParentId],
                EnableImages = false,
                EnableUserData = false
            }
        };
    }
}
