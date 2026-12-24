using MediaBrowser.Common.Plugins;

namespace Jellyfin.Plugin.ProviderLookup;

public sealed class Plugin : BasePlugin
{
    public override string Name => "Provider Lookup";
    public override Guid Id => new("64705d57-430e-46d4-970d-cc85cf32b838");
    public override string Description => "Find library items by IMDb, TMDb, TVDb or other external IDs.";
}
