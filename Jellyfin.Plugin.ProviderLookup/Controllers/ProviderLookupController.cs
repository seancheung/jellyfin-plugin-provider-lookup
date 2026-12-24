using MediaBrowser.Controller.Dto;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Net;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Querying;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;

namespace Jellyfin.Plugin.ProviderLookup.Controllers;

[ApiController]
[Authorize]
[Route("ProviderLookup")]
public sealed class ProviderLookupController(
    IAuthorizationContext authorization,
    ILibraryManager library,
    IDtoService dtoService) : ControllerBase
{
    [HttpGet("{provider}/{id}")]
    [ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
    [ProducesResponseType<QueryResult<BaseItemDto>>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status401Unauthorized)]
    [ProducesResponseType(StatusCodes.Status403Forbidden)]
    public async Task<ActionResult<QueryResult<BaseItemDto>>> GetItemsByProviderId(
        [FromRoute] string provider, [FromRoute] string id, [FromQuery] string? includeItemTypes = null)
    {
        var query = ProviderQuery.Create(provider, id, includeItemTypes);
        if (query is null)
            return BadRequest("Check the provider key, ID format and comma-separated Jellyfin item types.");

        var auth = await authorization.GetAuthorizationInfo(HttpContext);
        if (!auth.IsAuthenticated || (!auth.IsApiKey && auth.User is null))
            return Forbid();

        if (auth.User is not null) query.SetUser(auth.User);
        // Jellyfin compares "key:value" in the database. Check the pair separately
        // because a custom provider key or its ID can itself contain a colon.
        var (key, value) = query.HasAnyProviderId!.Single();
        var matches = library.GetItemList(query)
            .Where(item => item.ProviderIds.TryGetValue(key, out var stored) && stored == value)
            .ToArray();
        var items = dtoService.GetBaseItemDtos(matches, query.DtoOptions, auth.User);
        return new QueryResult<BaseItemDto>(items);
    }
}
