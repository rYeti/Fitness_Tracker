FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY FitTracker.Api.csproj .
RUN dotnet restore
COPY . .
RUN dotnet publish -c Release -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
WORKDIR /app
COPY --from=build /app/publish .
EXPOSE 8080
ENV ASPNETCORE_URLS=http://+:8080
# The image's built-in non-root user (uid 1654). The app writes nothing under /app
# and 8080 is an unprivileged port, so it needs nothing root has.
USER $APP_UID
ENTRYPOINT ["dotnet", "FitTracker.Api.dll"]
