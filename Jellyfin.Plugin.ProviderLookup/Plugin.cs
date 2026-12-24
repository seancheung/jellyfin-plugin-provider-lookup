using MediaBrowser.Common.Plugins;

namespace Jellyfin.Plugin.ProviderLookup;

public sealed class Plugin : BasePlugin
{
    public Plugin()
    {
        // The non-generic base class leaves plugin paths and version uninitialized.
        var assembly = typeof(Plugin).Assembly;
        SetAttributes(assembly.Location, Path.GetDirectoryName(assembly.Location)!, assembly.GetName().Version!);
    }

    public override string Name => "Provider Lookup";
    public override Guid Id => new("64705d57-430e-46d4-970d-cc85cf32b838");
    public override string Description => "Find library items by IMDb, TMDb, TVDb or other external IDs.";
}
