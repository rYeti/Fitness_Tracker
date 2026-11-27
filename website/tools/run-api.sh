#!/usr/bin/env bash
# Runs the API locally for the screenshot capture: Postgres on 127.0.0.1:5432,
# database "forgeform", the console bundle allowed from http://localhost:4173.
# Local-only settings; nothing here is a production value.
set -euo pipefail
cd "$(dirname "$0")/../../FitTracker.Api"
[ -f bin/Release/net10.0/FitTracker.Api.dll ] || dotnet build -c Release -nologo -v q
export ASPNETCORE_ENVIRONMENT=Development
export ASPNETCORE_URLS=http://127.0.0.1:5080
export ConnectionStrings__DefaultConnection="Host=127.0.0.1;Port=5432;Database=forgeform;Username=postgres"
export Jwt__Key="local-screenshot-signing-key-0123456789abcdef0123456789"
export Jwt__Issuer=forgeform-local
export Jwt__Audience=forgeform-local
export Cors__AllowedOrigins__0=http://localhost:4173
export Attachments__Provider=local
export Attachments__Local__BaseUrl=http://127.0.0.1:5080
exec dotnet bin/Release/net10.0/FitTracker.Api.dll
