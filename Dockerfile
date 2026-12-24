FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY Jellyfin.Plugin.ProviderLookup/*.csproj ./
RUN dotnet restore
COPY Jellyfin.Plugin.ProviderLookup/ ./
RUN dotnet publish -c Release --no-restore -o /out

FROM scratch AS artifacts
COPY --from=build /out/Jellyfin.Plugin.ProviderLookup.dll /
