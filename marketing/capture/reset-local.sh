#!/usr/bin/env bash
# Recreates the local throwaway database and restarts the API on :5080 (the seeds are not idempotent).
# Every value here is local; none is a production setting. See ../README.md.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
pkill -f FitTracker.Api.dll || true
pg_ctlcluster 16 main start 2>/dev/null || true
su postgres -c "psql -tc \"SELECT 1 FROM pg_roles WHERE rolname='forge'\" | grep -q 1 || psql -c \"CREATE USER forge WITH PASSWORD 'forge' SUPERUSER;\""
su postgres -c "dropdb --force --if-exists forgeform && createdb -O forge forgeform"
cd "$root/FitTracker.Api"
[ -f bin/Release/net10.0/FitTracker.Api.dll ] || dotnet build -c Release
ASPNETCORE_URLS=http://127.0.0.1:5080 \
ConnectionStrings__DefaultConnection="Host=127.0.0.1;Port=5432;Database=forgeform;Username=forge;Password=forge" \
Jwt__Key=local-screenshot-signing-key-0123456789abcdef0123456789 Jwt__Issuer=forgeform-local Jwt__Audience=forgeform-local \
Cors__AllowedOrigins__0=http://127.0.0.1:4173 \
Attachments__Provider=local Attachments__Local__Root=/tmp/forgeform-attachments \
Attachments__Local__BaseUrl=http://127.0.0.1:5080 Attachments__Local__SigningKey=local-screenshot-attachment-key-0123456789abcdef \
nohup dotnet bin/Release/net10.0/FitTracker.Api.dll > /tmp/forgeform-api.log 2>&1 &
for _ in $(seq 60); do curl -s -o /dev/null http://127.0.0.1:5080/api/TrainerLicence/prices && break; sleep 1; done
echo "API up on :5080 (log: /tmp/forgeform-api.log)"
