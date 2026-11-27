# Rate limits that see the client, and the move to .NET 10

The two High findings of the November 2026 security review (issue
rYeti/Fitness_Tracker#187, findings FF-SEC-001 and FF-SEC-002) and how they were
fixed. Neither one was a mistake you could see in a single line. The rate
limiter was written correctly for a machine the API doesn't run on. The
framework was a sound choice that ran out of support on a date nobody had
written down. Both fixes are small. This document is about why both problems
stayed invisible.

Line references are to the commit that introduced this document.

---

## 1. One IP address was every IP address

### 1a. What the limiter did

`Program.cs` has had per-IP limits on the endpoints that can be brute-forced
since before the trainer console existed. `auth` allows 5 requests a minute
and covers login, register, forgot-password and reset-password. `invite`
allows 10 a minute and covers invite redemption. Each policy partitions on
`HttpContext.Connection.RemoteIpAddress`: each address gets its own window.

That is the textbook setup. It assumes the TCP peer of the request is the
person sending it.

### 1b. What Cloud Run puts between them

The API runs on Cloud Run and is reached at its `run.app` address
(`server_config.dart`, `appsettings.json` `PublicBaseUrl`). Nothing like
Cloudflare or a load balancer of our own sits in front of it. TLS ends at
Google's front end, which opens its own connection to the container:

```
phone 203.0.113.7 ──TLS──▶ Google front end ──HTTP──▶ container :8080
                                                      RemoteIpAddress = front end
                           X-Forwarded-For: 203.0.113.7
```

So the address the limiter saw was the front end's, for every user. That made
the "per-IP" limit one bucket for the whole service. Five bad logins in a
minute, from anyone, and every sign-in, registration and password reset
answered 429 until the window ended. The limit didn't slow an attacker down.
It gave them a way to lock everyone out.

The client's address does reach the container, in `X-Forwarded-For`, which
the front end appends to. ASP.NET Core only uses that header if you add
`UseForwardedHeaders`, and the pipeline never did.

### 1c. Why nothing reported it

- **The compiler:** `RemoteIpAddress` is a perfectly good `IPAddress`.
  Whether it means what the code assumes depends on the deployment, and the
  compiler can't know the deployment.
- **The tests:** a test host has no proxy, so the address is whatever the test
  sets. Every rate-limit test that could have been written would have passed.
- **Development and E2E:** locally the browser talks straight to Kestrel, so
  the peer really is the client. The bug only exists in production.
- **Production:** a lockout lasts at most a minute and shows up as a few 429s
  in a log nobody watches. The repo had already noticed the risk:
  `docs/legal-compliance-eu-de.md` §10 item 6 said "Behind Cloud Run's proxy
  that may be one bucket for everyone" and left it open.

The general lesson: **a value that describes the network describes the
network you tested on.** The client's address, the scheme (`http` vs
`https`) and the host header all change meaning behind a proxy. Any code that
reads them needs a decision about which proxy it trusts, and that decision
belongs to the deployment, not to the code.

### 1d. The fix: believe one hop, and only on Cloud Run

`ClientAddress.UseCloudRunClientAddress` (`ClientAddress.cs`) is the first
middleware in the pipeline (`Program.cs:492`). Everything after it, the rate
limiter above all, sees the client's address. Two choices in it aren't
obvious.

**`ForwardLimit = 1`, with `KnownIPNetworks` and `KnownProxies` cleared.**
`X-Forwarded-For` is a list, and anyone can write the start of it. A client
can send `X-Forwarded-For: 10.9.9.9`, and the front end turns it into
`10.9.9.9, 203.0.113.7`. Only the last entry was written by someone we trust,
so the middleware reads exactly one entry from the right. By default it would
also refuse to act unless the TCP peer is on a known-proxy list. Google
doesn't publish the front end's addresses, and only the front end can reach
the container, so the list is cleared.

| `X-Forwarded-For` the container receives | Address the limiter uses |
|---|---|
| `203.0.113.7` | `203.0.113.7` |
| `10.9.9.9, 203.0.113.7` (client wrote the first entry) | `203.0.113.7` |
| none | the TCP peer, as before |

**Only when `K_SERVICE` is set.** Cloud Run sets that variable in every
container it starts. Anywhere else (a laptop, the E2E stack, a future host)
there is no front end appending the real address. Trusting the header there
would let any client choose its own bucket by sending a new value each time.
Turning it on unconditionally would be the same mistake as before, the other
way round: code written for a proxy, running without one. If the API ever
moves behind a different proxy (Cloudflare, a Google load balancer), this is
the line to revisit. A load balancer appends its own address after the
client's, so "the last entry" would be the load balancer.

Only `X-Forwarded-For` is forwarded. Forwarding `X-Forwarded-Proto` would
make every request look like HTTPS, which changes what `UseHttpsRedirection`
does and what `SecurityHeaders` assumes (`SecurityHeaders.cs`). Those are
separate decisions and weren't needed here.

### 1e. A budget per account

Once the address is right, the per-IP limit does what it says: five tries per
minute per address. Someone renting a thousand addresses gets five thousand.
Credential stuffing is exactly that attack, so login also gets a budget per
username: `LoginAttemptLimiter`, 10 attempts per 15 minutes
(`ClientAddress.cs:53`, checked at `AuthController.cs:38`).

It is checked in the controller, not added as a fifth `AddPolicy`. A
rate-limit policy chooses its partition from the `HttpContext` before model
binding, and it is synchronous. The username is in the JSON body, which a
policy can't read without buffering and parsing the body itself. By the time
`Login` runs, the body is a `LoginRequestDto`, and the check is one call. When
the budget is spent, the answer is 429, the same status the IP policy uses, so
the app needs nothing new.

The key is the username exactly as typed. `GetUserByUsernameAsync` matches
exactly, so `Sam` and `sam` aren't the same account, and guesses against one
can't unlock the other.

Two limits are accepted and marked with a `shortcut:` comment:

- **The budgets live in memory, per instance.** With N Cloud Run instances,
  an account gets up to N × 10 guesses per window. Today that is one or two
  instances. Sharing the count would mean a store (Postgres or Redis) on every
  login.
- **Someone who knows a username can lock that account out of password
  login** for up to 15 minutes, by spending its budget. Every per-account limit
  has this property. It is much smaller than what it replaces (anyone could
  lock out everyone), and a signed-in device keeps working because refresh
  doesn't go through `Login`.

### 1f. The cancellation form gets its own bucket

`POST api/cancellation`, the §312k button (`docs/legal-compliance-eu-de.md`
§20), used to share the `auth` policy. With correct addresses, sharing still
meant a user who mistyped their password five times couldn't send a
cancellation from the same network in that minute, and the reverse. A
consumer's statutory right to cancel shouldn't depend on their sign-in
attempts, so it has a `cancellation` policy of the same shape
(`Program.cs:130`).

### 1g. What pins it

`RateLimitTests` builds a pipeline with a fixed TCP peer (standing in for the
front end) and a 1-per-minute limit:

- on Cloud Run, two `X-Forwarded-For` values get two buckets;
- on Cloud Run, an earlier entry written by the client doesn't change the
  bucket;
- off Cloud Run, the header changes nothing;
- the 11th login for one username answers 429 while another username still
  gets 401.

The first two tests fail against the old pipeline. The third is what the old
pipeline did everywhere, and it stays correct off Cloud Run. What the tests
can't prove is that Cloud Run really appends the client as the last entry,
which is the platform's documented behaviour. The check for that is after
deploy: six bad logins from one network, then a login from a different
network must answer 401, not 429.

---

## 2. A framework with an end date

### 2a. What end of support means

The API targeted `net8.0`. .NET 8 was a long-term-support release, supported
until 10 November 2026. After that date Microsoft ships no more fixes for the
runtime, Kestrel or ASP.NET Core 8, and the `aspnet:8.0` image stops getting
patched layers. Nothing breaks on the day, which is what makes it dangerous:
the API keeps working until the first unpatched vulnerability in the HTTP
stack, JWT validation or SignalR is published. From then on, the fix exists
only for a framework version the API isn't on, and the upgrade happens under
pressure.

.NET 10 is the current LTS release, supported until November 2028. .NET 9 was
an 18-month release that runs out sooner than 10, so it was skipped.

### 2b. What changed

| Where | Before | After |
|---|---|---|
| `FitTracker.Api.csproj`, `FitTracker.Api.Tests.csproj` | `net8.0` | `net10.0` |
| JwtBearer, EF Core Design/Sqlite, TestHost | 8.0.10 | 10.0.15 |
| Npgsql.EntityFrameworkCore.PostgreSQL | 8.0.10 | 10.0.3 |
| MailKit | 4.17.0 | 4.18.2 (see 2d) |
| Microsoft.Extensions.Configuration.Json | 10.0.5 | removed (part of the ASP.NET Core 10 shared framework) |
| `Dockerfile` | `sdk:8.0` / `aspnet:8.0` | `sdk:10.0` / `aspnet:10.0` |
| `api.yml` | SDK 8.0.x, dotnet-ef 8.0.10 | SDK 10.0.x, dotnet-ef 10.0.15 |
| `website/tools/run-api.sh` | `bin/Release/net8.0` | `bin/Release/net10.0` |

The compiler found exactly two code changes:

- **`ExecuteUpdate` takes an `Action`, not an expression**
  (`SyncChanges.cs:155`). EF Core 10 replaced
  `Expression<Func<SetPropertyCalls<T>, SetPropertyCalls<T>>>` with
  `Action<UpdateSettersBuilder<T>>`, so setters can be built with ordinary
  `if`s. The lambda body is unchanged. This is the stamp `TouchWhereAsync`
  writes before a bulk write (`docs/sync-architecture.md`), and
  `SyncChangeTrackingTests` checks that bulk statements stamp the root they
  change.
- **`KnownNetworks` became `KnownIPNetworks`** in `ClientAddress.cs`, so the
  code from section 1 builds without the deprecation warning.

### 2c. The trap that wasn't hit: `Migrate()` at startup

`Program.cs` calls `db.Database.Migrate()` as the API starts. Since EF Core 9,
`Migrate()` throws if the model differs from the latest migration snapshot
(`PendingModelChangesWarning` is an error now, not a log line). A newer
provider can see an unchanged model differently: a different default type
mapping, or an annotation it now writes. In that case the first deploy of the
upgrade would fail to start, and Cloud Run would keep serving the old
revision. That is safe, but only once you know why the deploy failed.

`dotnet ef migrations has-pending-model-changes` under EF 10 reports none, and
CI runs the same check with the matching tool. To check the real path, the
.NET 8 build was started against an empty Postgres 16 database, where it
applied all 48 migrations. The .NET 10 build was then started on that same
database. It applied nothing, started, registered a user and signed them in.

### 2d. A vulnerability the upgrade brought in

Retargeting changed which dependencies NuGet resolved. On `net10.0`, MimeKit
4.17 (under MailKit, which sends the reset and cancellation emails) resolved
`System.Security.Cryptography.Pkcs` 10.0.0, which has a high-severity advisory
(GHSA-846f-f764-76mx) and a moderate one (GHSA-2fmv-rv2c-59x7). MailKit 4.18.2
depends on Pkcs 10.0.13, and `dotnet list package --vulnerable
--include-transitive` now reports nothing for either project.

The lesson: **a framework upgrade is a dependency upgrade you didn't choose.**
Each package picks its dependencies per target framework, so a new target
can resolve different versions of everything underneath. Rerun the
vulnerability check after retargeting, not only after editing a version
number.

### 2e. What still has to be checked after deploy

- `dotnet --info` in the deployed image reports 10.x. The image wasn't built
  in this session (no Docker daemon), so the deploy workflow's build is the
  first.
- The revision starts. If `Migrate()` throws, Cloud Run keeps the old
  revision serving and the logs name the exception.
- The section 1g check: six bad logins from one network, then a login from
  another.
