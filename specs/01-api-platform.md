# API platform — spec

Prefix `PLAT` · Status: as-built 2026-11-22 · Code: `FitTracker.Api/Program.cs`, `ApiErrorShape.cs`, `RequestLimits.cs`, `SecurityHeaders.cs`, `ClientAddress.cs`, `Filters/`, `Services/ClientIds.cs`, `Services/ClaimsPrincipalExtensions.cs`, `Data/` (`SyncChangeInterceptor`)

## 1. Purpose
The cross-cutting rules every API endpoint inherits: how a refusal looks, how much a caller
may send, which headers go out, who may call from a browser, how the caller is identified,
and how a write is recorded so sync and live updates can see it.

## 2. Scope
In: middleware, filters, error bodies, rate/size limits, CORS, forwarded headers, caller
claims, client-minted ids, change stamping and tombstones.
Out: what each feature does with them (feature specs); token issuance (`AUTH`); the sync
feed's contents (`SYNC`).

## 3. Domain model
- **Sync root** (`ISyncRoot`): a row with `UpdatedAt`, stamped by `SyncChangeInterceptor`,
  never by hand. Roots: Exercise, Workout, WorkoutPlan, ScheduledWorkout, Meal, FoodItem,
  MealTemplate, UserSettings, WeightTracking, BodyMeasurement.
- **SyncTombstone** `(UserId, EntityType, EntityId, DeletedAt)`: written in the same
  transaction as a deleted root (and a deleted meal food).
- **Data area** (`DataAreas`): each root maps to one of `workouts`, `sessions`, `nutrition`,
  `weight`, `measurements`, `checkIns`.

## 4. Requirements

**Errors**
- PLAT-R1 Every JSON error body SHALL carry `status`, `message` and `errors` (an object of
  field → messages), added beside the body's own fields, never replacing one.
- PLAT-R2 A plain-text `NotFound("…")` SHALL stay plain text.
- PLAT-R3 Outside Development, unhandled exceptions SHALL go through the exception handler,
  which keeps Kestrel's 413.
- PLAT-R4 Every action a browser form posts to SHALL carry `[SkipStatusCodePages]`.
- PLAT-R5 A 401 that means "the session is over" SHALL carry `WWW-Authenticate: Bearer`;
  clients read the verdict from the header, never the body.

**Limits**
- PLAT-R6 JSON request bodies SHALL be capped at 1 MB.
- PLAT-R7 Every action binding a `[FromBody]` collection SHALL carry `[BatchLimit]` (500
  items). A reflection test fails without it.
- PLAT-R8 Each authenticated user SHALL get 600 requests a minute (the global limiter,
  `RequestLimits.PerUser`) and 60 chat sends a minute (`ChatSendLimiter`).
- PLAT-R9 Named policies SHALL apply per client address: `auth` 5/min, `cancellation`
  5/min, `invite` 10/min, `store-refresh` 10/min; webhooks (`webhook`,
  `revenuecat-webhook`) 300/min global.
- PLAT-R10 Sign-in SHALL additionally be limited per account in the controller
  (`LoginAttemptLimiter`), because a policy cannot read the body.

**Network identity**
- PLAT-R11 WHERE `K_SERVICE` is set (Cloud Run), the API SHALL trust only the last
  `X-Forwarded-For` entry (`ForwardLimit = 1`); elsewhere it SHALL trust none.
- PLAT-R12 The API SHALL write its security headers itself (`UseSecurityHeaders()`), since
  `UseHsts()` sends nothing behind Cloud Run.
- PLAT-R13 CORS SHALL be origin-explicit and credentialed from `Cors:AllowedOrigins`. IF
  none are configured, THEN it SHALL fall back to any-origin without credentials and log a
  warning (on purpose: degrade browser SignalR, never take the API down).
- PLAT-R14 Outside Development, development defaults (dev keys, `AllowedHosts: *`,
  `Prefer` TLS) SHALL be refused or overridden, except the CORS fallback above.

**Caller**
- PLAT-R15 A caller's id SHALL be read only through `ClaimsPrincipal.TryGetUserId`, which
  refuses an all-zero id. A controller that can't read it SHALL answer 401.
- PLAT-R16 A new kind of claim read SHALL be added to the `ClaimReads` table with a case in
  its theory (`Nothing_else_in_the_api_reads_a_callers_claims`).

**Client-minted ids**
- PLAT-R17 A create SHALL accept an optional client `Id` and go through
  `ClientIds.CreateOrResolveAsync`: an id the caller already owns resolves to the existing
  row unchanged; an id another user owns is 409 (`ClientIdConflictFilter`); an id with a
  tombstone is 410 (`ClientIdGoneFilter`).
- PLAT-R18 A list replace SHALL go through `ReplaceListAsync`.
- PLAT-R19 A stored reference (`FoodItemId`, `ExerciseId`) SHALL be refused only when the
  row exists and belongs to someone else, never for being unknown.

**Change stamping**
- PLAT-R20 Every write through the change tracker SHALL stamp its root's `UpdatedAt` and
  record the change with its owner (`ReadOwnersAsync`, each table at most once per save).
- PLAT-R21 IF a write bypasses the change tracker (`ExecuteDelete`/`ExecuteUpdate`, an
  `ON DELETE` rule), THEN the root SHALL be stamped by predicate inside the same
  transaction, immediately before the write (`TouchWhereAsync`), and a deleted root SHALL
  get its tombstone in that transaction.
- PLAT-R22 A guard like "no logged sets" SHALL be repeated in the delete's own predicate,
  never only checked in an earlier read.
- PLAT-R23 A new synced root SHALL be one row in `DataAreas` and SHALL be added to every
  hand-listed place in `docs/trainer-body-measurements.md` §6.

**Startup**
- PLAT-R24 The startup `Migrate()` SHALL fail on pending model changes; a framework or EF
  upgrade SHALL run `has-pending-model-changes` first.

## 5. Invariants
- PLAT-I1 A value that describes the network (address, scheme, host) is only true on the
  network it was tested on (`docs/security-rate-limits-and-dotnet10.md`).
- PLAT-I2 A cap the app can reach stops a device syncing; batch caps stay above any real
  device's batch (`docs/security-medium-findings.md`).
- PLAT-I3 A write the interceptor can't see is invisible to sync and live updates until it
  is stamped by hand (`docs/sync-architecture.md`, part four).

## 6. Interfaces
Middleware order and policies in `Program.cs`; filters `RequireEntitledLicenceFilter`
(`LIC`), `ClientIdConflictFilter`, `ClientIdGoneFilter`; attributes `[BatchLimit]`,
`[SkipStatusCodePages]`.

## 7. Non-functional
- Target framework .NET 10; after a retarget, run
  `dotnet list package --vulnerable --include-transitive`.
- Advisory checks never gate a deploy (`OPS`).

## 8. Acceptance criteria
- Given an action with a `[FromBody] List<…>` and no `[BatchLimit]`, the reflection guard
  fails (PLAT-R7).
- Given a create with an id the caller already used, the API returns the existing row and
  changes nothing (PLAT-R17).
- Given a create with a deleted id, the API answers 410 (PLAT-R17).
- Given a request off Cloud Run with a forged `X-Forwarded-For`, the rate limiter buckets it
  by the socket address (PLAT-R11).

## 9. Open questions
None.

## 10. Sources
`docs/api-error-shapes.md`, `docs/security-rate-limits-and-dotnet10.md`,
`docs/security-medium-findings.md`, `docs/security-low-findings-data-chat-platform.md`,
`docs/cors-and-signalr.md`, `docs/sync-architecture.md` (API side), `docs/trainer-body-measurements.md` §6.
