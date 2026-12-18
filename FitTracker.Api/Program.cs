using System.Text;
using System.Threading.RateLimiting;
using FirebaseAdmin;
using FitTracker.Api;
using FitTracker.Api.Data;
using FitTracker.Api.Repositories;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Google.Apis.Auth.OAuth2;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi.Models;
using FitTracker.Api.Hubs;


var builder = WebApplication.CreateBuilder(args);

// ── Services ────────────────────────────────────────────────
// FF-SEC-029: TLS to the database unless the connection string chooses its own SSL mode.
var (dbConnection, dbAllowsPlaintext) = DatabaseTls.Enforce(
    builder.Configuration.GetConnectionString("DefaultConnection"), builder.Environment.IsDevelopment());
builder.Services.AddDbContext<AppDbContext>(options => options.UseNpgsql(dbConnection));
// A create given an id that belongs to someone else answers 409 from every controller,
// and one given an id the caller deleted answers 410 (see Services/ClientIds.cs).
builder.Services.AddControllers(options =>
{
    options.Filters.Add<FitTracker.Api.Filters.ClientIdConflictFilter>();
    options.Filters.Add<FitTracker.Api.Filters.ClientIdGoneFilter>();
});
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(options =>
{
    options.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
    {
        Name = "Authorization",
        Type = SecuritySchemeType.ApiKey,
        Scheme = "Bearer",
        BearerFormat = "JWT",
        In = ParameterLocation.Header,
        Description = "Enter: Bearer {token}"
    });
    options.AddSecurityRequirement(new OpenApiSecurityRequirement
    {
        {
            new OpenApiSecurityScheme
            {
                Reference = new OpenApiReference
                {
                    Type = ReferenceType.SecurityScheme,
                    Id = "Bearer"
                }
            },
            Array.Empty<string>()
        }
    });
});

// Browser origins allowed to call the API. Native mobile/desktop clients don't
// send an Origin header, so none of this applies to them — this exists for the
// Flutter web build (the Trainer Console) and SignalR.
//
// SignalR's browser clients send credentials on the negotiate request, and
// AllowCredentials cannot be combined with AllowAnyOrigin — ASP.NET Core throws
// at runtime if you try — so allowed origins have to be listed explicitly.
//
// Trailing slashes are trimmed because WithOrigins matches the serialised
// origin exactly: "https://app.example.com/" never matches a real request.
var corsOrigins = (builder.Configuration.GetSection("Cors:AllowedOrigins").Get<string[]>() ?? [])
    .Where(origin => !string.IsNullOrWhiteSpace(origin))
    .Select(origin => origin.Trim().TrimEnd('/'))
    .Distinct(StringComparer.OrdinalIgnoreCase)
    .ToArray();

// Dev defaults live here rather than in appsettings.json on purpose:
// configuration providers override arrays *per index*, so a committed
// two-entry list plus a one-entry environment override would leave the
// second localhost entry trusted in production.
// `flutter run -d chrome` picks a random port unless you pass --web-port.
if (corsOrigins.Length == 0 && builder.Environment.IsDevelopment())
{
    corsOrigins = ["http://localhost:5000", "http://127.0.0.1:5000"];
}

builder.Services.AddCors(options =>
{
    options.AddPolicy("AllowFlutter", policy =>
    {
        if (corsOrigins.Length > 0)
        {
            policy.WithOrigins(corsOrigins)
                  .AllowAnyMethod()
                  .AllowAnyHeader()
                  .AllowCredentials();
        }
        else
        {
            // No origins configured. Rather than take the API down over a
            // missing setting, fall back to the previous behaviour — which is
            // legal only without credentials. Browser SignalR will fail until
            // Cors:AllowedOrigins is set; everything else keeps working.
            // The warning is logged at startup below.
            policy.AllowAnyOrigin()
                  .AllowAnyMethod()
                  .AllowAnyHeader();
        }
    });
});

// Throttles brute-force-able endpoints (login/register/password-reset/invite-join)
// by client IP. Fixed-window is sufficient here — these are abuse guards, not
// precision traffic shaping. The IP is only the client's because
// UseCloudRunClientAddress runs first; login also has a per-username budget
// (LoginAttemptLimiter). See docs/security-rate-limits-and-dotnet10.md.
builder.Services.AddHttpContextAccessor(); // AuthService: a browser gets a shorter session (FF-SEC-009)
builder.Services.AddSingleton<LoginAttemptLimiter>();
builder.Services.AddSingleton<CancellationConfirmationLimiter>();
builder.Services.AddSingleton<ChatSendLimiter>();
// FF-SEC-008: no JSON body needs Kestrel's 30 MB default. See RequestLimits.
builder.WebHost.ConfigureKestrel(kestrel => kestrel.Limits.MaxRequestBodySize = RequestLimits.MaxBodyBytes);
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;

    // Every signed-in caller, on every route (FF-SEC-008). Runs after UseAuthentication, so the
    // user is known; anonymous requests are left to the per-IP policies below.
    options.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(RequestLimits.PerUser);

    options.AddPolicy("auth", httpContext =>
        RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = 5,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0
            }));

    // The §312k cancellation form: the same shape as "auth", but its own bucket,
    // so a burst of sign-ins can't block a cancellation or the other way round.
    options.AddPolicy("cancellation", httpContext =>
        RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = 5,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0
            }));

    // The app's error reports (docs/error-reporting.md). The app sends each error once per
    // run and at most 20 a run, so this is only a ceiling for someone posting by hand.
    options.AddPolicy("client-errors", httpContext =>
        RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = 30,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0
            }));

    options.AddPolicy("invite", httpContext =>
        RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = 10,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0
            }));

    // The Stripe webhook is anonymous, so it needs a ceiling — but a generous
    // one, partitioned globally rather than by IP. Stripe retries in bursts
    // from its own address range, and throttling a legitimate retry means a
    // trainer's subscription change silently doesn't land.
    options.AddPolicy("webhook", _ =>
        RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: "stripe-webhook",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = 300,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0
            }));

    // Same generous, anonymous-webhook shape as "webhook" above, but its own
    // policy rather than shared: that one's partition key is hardcoded to
    // "stripe-webhook", and reusing it would silently pool RevenueCat's
    // traffic into Stripe's bucket.
    // Each call makes a request to RevenueCat. Per user, not per IP: everyone
    // in one gym shares an address, and this runs after authentication.
    options.AddPolicy("store-refresh", httpContext =>
        RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: httpContext.User.TryGetUserId(out var userId) ? userId.ToString() : "unknown",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = 10,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0
            }));

    options.AddPolicy("revenuecat-webhook", _ =>
        RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: "revenuecat-webhook",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = 300,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0
            }));
});

builder.Services.AddAuthentication(options =>
{
    options.DefaultAuthenticateScheme = JwtBearerDefaults.AuthenticationScheme;
    options.DefaultChallengeScheme = JwtBearerDefaults.AuthenticationScheme;
})
.AddJwtBearer(option =>
{
    option.TokenValidationParameters = new TokenValidationParameters
    {
        ValidateIssuer = true,
        ValidateAudience = true,
        ValidateLifetime = true,
        ValidateIssuerSigningKey = true,
        ValidIssuer = builder.Configuration["Jwt:Issuer"],
        ValidAudience = builder.Configuration["Jwt:Audience"],
        IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(builder.Configuration["Jwt:Key"]!)),
        ClockSkew = TimeSpan.Zero
    };

    option.Events = new JwtBearerEvents
    {
        OnMessageReceived = context =>
        {
            var accessToken = context.Request.Query["access_token"];
            var path = context.HttpContext.Request.Path;
            if (!string.IsNullOrEmpty(accessToken) && path.StartsWithSegments("/hubs/chat"))
            {
                context.Token = accessToken;
            }
            return Task.CompletedTask;
        },
        // FF-SEC-010 (hub tickets open the hub only) and FF-SEC-014 (ended sessions).
        OnTokenValidated = AccessTokenChecks.ValidateAsync
    };
});

// Signal R
builder.Services.AddSignalR();

// JSON to phones compressed, and a validation 400 logged with what was wrong.
// See docs/mobile-data-usage.md.
builder.Services.AddApiResponseCompression();
builder.Services.AddValidationFailureLogging();
// status/message/errors on every JSON error, beside its own fields. docs/api-error-shapes.md.
builder.Services.AddApiErrorShapes();

// ChatHub remembers which callers hold a trainer licence, per instance.
builder.Services.AddMemoryCache();

builder.Services.AddScoped<IUserRepository, UserRepository>();
builder.Services.AddScoped<IAuthService, AuthService>();
builder.Services.AddScoped<ISubscriptionCanceller, SubscriptionCanceller>();
builder.Services.AddHttpClient();
builder.Services.AddScoped<IWeightTrackingRepository, WeightTrackingRepository>();
builder.Services.AddScoped<IWeightTrackingService, WeightTrackingService>();
builder.Services.AddScoped<IBodyMeasurementRepository, BodyMeasurementRepository>();
builder.Services.AddScoped<IBodyMeasurementService, BodyMeasurementService>();
builder.Services.AddScoped<IProgressPhotoRepository, ProgressPhotoRepository>();
builder.Services.AddScoped<IProgressPhotoService, ProgressPhotoService>();
builder.Services.AddScoped<IAvatarService, AvatarService>();
builder.Services.AddScoped<IExerciseRepository, ExerciseRepository>();
builder.Services.AddScoped<IExerciseService, ExerciseService>();
builder.Services.AddScoped<IWorkoutRepository, WorkoutRepository>();
builder.Services.AddScoped<IWorkoutPlanRepository, WorkoutPlanRepository>();
builder.Services.AddScoped<IScheduledWorkoutRepository, ScheduledWorkoutRepository>();
builder.Services.AddScoped<IWorkoutService, WorkoutService>();
builder.Services.AddScoped<IWorkoutPlanService, WorkoutPlanService>();
builder.Services.AddScoped<IScheduledWorkoutService, ScheduledWorkoutService>();
builder.Services.AddScoped<IFoodItemRepository, FoodItemRepository>();
builder.Services.AddScoped<IFoodItemService, FoodItemService>();
builder.Services.AddScoped<IMealRepository, MealRepository>();
builder.Services.AddScoped<IMealService, MealService>();
builder.Services.AddScoped<IUserSettingsRepository, UserSettingsRepository>();
builder.Services.AddScoped<IUserSettingsService, UserSettingsService>();
builder.Services.AddScoped<IMealTemplateRepository, MealTemplateRepository>();
builder.Services.AddScoped<IMealTemplateService, MealTemplateService>();
builder.Services.AddScoped<ITrainerMealTemplateRepository, TrainerMealTemplateRepository>();
builder.Services.AddScoped<ITrainerMealTemplateService, TrainerMealTemplateService>();
builder.Services.AddScoped<ISyncTombstoneRepository, SyncTombstoneRepository>();
builder.Services.AddScoped<ISyncFeedService, SyncFeedService>();
builder.Services.AddScoped<ITrainerClientRepository, TrainerClientRepository>();
builder.Services.AddScoped<ITrainerClientService, TrainerClientService>();
builder.Services.AddScoped<ITrainerLicenceRepository, TrainerLicenceRepository>();
builder.Services.AddScoped<ITrainerLicenceService, TrainerLicenceService>();
builder.Services.AddSingleton<LicencePlanCatalog>();
builder.Services.AddSingleton<LicenceStateMachine>();
builder.Services.AddScoped<FitTracker.Api.Filters.RequireEntitledLicenceFilter>();
builder.Services.AddScoped<ITrainerNutrientPinRepository, TrainerNutrientPinRepository>();
builder.Services.AddScoped<IUserNutrientPinRepository, UserNutrientPinRepository>();
builder.Services.AddScoped<IRevenueCatSubscriptionRepository, RevenueCatSubscriptionRepository>();
builder.Services.AddScoped<IRevenueCatService, RevenueCatService>();
builder.Services.AddSingleton<RevenueCatStateMachine>();
builder.Services.AddScoped<ITrainerRosterService, TrainerRosterService>();
builder.Services.AddScoped<ITrainerClientProgressService, TrainerClientProgressService>();
builder.Services.AddScoped<ITrainerClientNutritionService, TrainerClientNutritionService>();
builder.Services.AddScoped<ITrainerWorkoutBuilderService, TrainerWorkoutBuilderService>();
builder.Services.AddScoped<ICheckInWeekCalculator, CheckInWeekCalculator>();
builder.Services.AddScoped<IWeeklyCheckInRepository, WeeklyCheckInRepository>();
builder.Services.AddScoped<ICheckInService, CheckInService>();
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddScoped<IWorkoutPlanTemplateRepository, WorkoutPlanTemplateRepository>();
builder.Services.AddScoped<IWorkoutPlanTemplateService, WorkoutPlanTemplateService>();
builder.Services.AddScoped<ITrainerProgrammeService, TrainerProgrammeService>();
builder.Services.AddTransient<IEmailService, GmailApiEmailService>();
builder.Services.AddScoped<IChatRepository, ChatRepository>();
builder.Services.AddScoped<IChatService, ChatService>();
builder.Services.AddScoped<IUserChatKeyRepository, UserChatKeyRepository>();
builder.Services.AddScoped<IDeviceTokenRepository, DeviceTokenRepository>();
builder.Services.AddScoped<IPushNotificationService, PushNotificationService>();
builder.Services.AddScoped<IChatAttachmentRepository, ChatAttachmentRepository>();
builder.Services.AddScoped<IExerciseMediaRepository, ExerciseMediaRepository>();
builder.Services.AddScoped<IExerciseMediaService, ExerciseMediaService>();
builder.Services.AddScoped<IChatAttachmentService, ChatAttachmentService>();
builder.Services.AddHostedService<ChatAttachmentReaper>();
builder.Services.AddHostedService<RetentionSweeper>();

// Singleton: it holds a scope factory and a logger and nothing else. It has to
// outlive the hub invocation that queues work on it, which is the entire point.
builder.Services.AddSingleton<IChatPushDispatcher, ChatPushDispatcher>();

// Live updates (docs/sync-architecture.md, part four). The log is per request, and the
// request's AppDbContext is given it, so every write the request commits is recorded in it;
// LiveUpdateMiddleware hands what committed to the dispatcher, which — like the chat push
// above, and a singleton for the same reason — runs the notifier on a scope of its own after
// the request.
builder.Services.AddScoped<ChangedDataLog>();
builder.Services.AddScoped<LiveUpdateNotifier>();
builder.Services.AddSingleton<ChatConnections>(); // FF-SEC-019
builder.Services.AddSingleton<ILiveUpdateDispatcher, LiveUpdateDispatcher>();

// Push transport. Configured or not, the API serves every request identically --
// the same posture as the Stripe and CORS blocks below: log loudly, keep serving.
// Without credentials chat still works end to end; it just doesn't notify.
var fcmCredentialsBase64 = builder.Configuration["Fcm:ServiceAccountJsonBase64"];
if (!string.IsNullOrWhiteSpace(fcmCredentialsBase64))
{
    // Base64 rather than raw JSON because deploy.yml passes every setting in one
    // comma-joined --set-env-vars string and gcloud splits it on commas. A
    // service-account JSON is full of them. Base64 has none.
    var fcmJson = Encoding.UTF8.GetString(Convert.FromBase64String(fcmCredentialsBase64));
    var firebaseApp = FirebaseApp.Create(new AppOptions
    {
        Credential = GoogleCredential.FromJson(fcmJson),
        ProjectId = builder.Configuration["Fcm:ProjectId"],
    });
    builder.Services.AddSingleton(firebaseApp);
    builder.Services.AddSingleton<IPushSender, FirebasePushSender>();
}
else
{
    builder.Services.AddSingleton<IPushSender, DisabledPushSender>();
}

// Attachment blob store. Same posture as push above: configured or not, the API
// serves chat identically — without a store, `GET api/chat/attachments/capabilities`
// reports itself disabled and the client never shows the attach affordance in
// the first place, rather than the endpoint failing on first use. See
// docs/chat-attachments.md.
// Case-insensitive: "R2" silently fell through to the disabled store, which
// looks from the client exactly like never having set the secrets at all.
var attachmentsProvider = builder.Configuration["Attachments:Provider"]?.Trim().ToLowerInvariant();
switch (attachmentsProvider)
{
    case "r2":
        builder.Services.AddSingleton<IChatAttachmentStore>(_ => new R2ChatAttachmentStore(
            accountId: builder.Configuration["Attachments:R2:AccountId"]!,
            bucket: builder.Configuration["Attachments:R2:Bucket"]!,
            accessKeyId: builder.Configuration["Attachments:R2:AccessKeyId"]!,
            secretAccessKey: builder.Configuration["Attachments:R2:SecretAccessKey"]!,
            // The bucket's jurisdiction is a property of the bucket itself, set
            // once at creation and unable to change afterward — this flag exists
            // so the endpoint we sign against matches whichever bucket was
            // actually created, not so anyone can flip it later.
            //
            // Defaults to true because this deployment's actual R2 bucket was
            // created with EU jurisdiction — Cloudflare's own platform default
            // (non-EU) is not what applies here. This is a fallback for the
            // case `R2_EU_JURISDICTION` is left unset, not a guess: a bucket
            // created without explicitly choosing EU jurisdiction would need
            // it set to `false` instead, since a wrong value here has no
            // server-side symptom. Presigning is an entirely offline
            // computation, so the mint still succeeds and this API sees
            // nothing wrong — the failure lands on the client, as an
            // unexplained PUT/GET error, with nothing in the API's logs.
            euJurisdiction: builder.Configuration.GetValue("Attachments:R2:EuJurisdiction", true)));
        break;

    case "local":
        // Dev/E2E only. See LocalDiskChatAttachmentStore's own remarks for why
        // "bytes never pass through the API" is deliberately not true here.
        // FF-SEC-024: the fallback key is in the source, so anyone could sign a URL with it.
        var localSigningKey = LocalDiskChatAttachmentStore.SigningKeyFor(
            builder.Configuration["Attachments:Local:SigningKey"], builder.Environment.IsDevelopment());
        builder.Services.AddSingleton<LocalDiskChatAttachmentStore>(_ => new LocalDiskChatAttachmentStore(
            root: builder.Configuration["Attachments:Local:Root"] ?? Path.Combine(Path.GetTempPath(), "forgeform-chat-attachments"),
            signingKey: localSigningKey,
            baseUrl: builder.Configuration["Attachments:Local:BaseUrl"] ?? "http://localhost:5000"));
        builder.Services.AddSingleton<IChatAttachmentStore>(sp => sp.GetRequiredService<LocalDiskChatAttachmentStore>());
        break;

    default:
        builder.Services.AddSingleton<IChatAttachmentStore, DisabledChatAttachmentStore>();
        break;
}


// ── Build ────────────────────────────────────────────────────
var app = builder.Build();

using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    db.Database.Migrate();
}

// Surface the CORS posture at startup — a missing origins list is otherwise
// invisible until a browser fails a preflight, which is a confusing place to
// discover it.
if (corsOrigins.Length > 0)
{
    app.Logger.LogInformation(
        "CORS: credentialed requests allowed from {Origins}", string.Join(", ", corsOrigins));
}
else
{
    app.Logger.LogWarning(
        "CORS: no Cors:AllowedOrigins configured — falling back to any-origin without credentials. " +
        "SignalR browser clients will fail their negotiate request until origins are set. " +
        "See docs/cors-and-signalr.md.");
}

if (dbAllowsPlaintext)
{
    app.Logger.LogWarning(
        "Database: the connection string's SSL Mode allows an unencrypted connection. " +
        "Use Require or VerifyFull. See docs/security-low-findings-data-chat-platform.md.");
}

if (string.IsNullOrWhiteSpace(fcmCredentialsBase64))
{
    app.Logger.LogWarning(
        "Push: no Fcm:ServiceAccountJsonBase64 configured — chat works, but nobody is " +
        "notified while their app is closed. Set FCM_SERVICE_ACCOUNT_BASE64 and " +
        "FCM_PROJECT_ID. See docs/chat-architecture.md.");
}

// Stripe. Configured once at startup rather than per request; the SDK reads
// this static for every call it makes.
var stripeKey = builder.Configuration["Stripe:SecretKey"];
if (!string.IsNullOrWhiteSpace(stripeKey))
{
    Stripe.StripeConfiguration.ApiKey = stripeKey;

    var unpricedTiers = LicencePlanCatalog.PurchasableTiers
        .Where(tier => string.IsNullOrWhiteSpace(builder.Configuration[$"Stripe:Prices:{tier}"]))
        .ToArray();
    if (unpricedTiers.Length > 0)
    {
        // A tier with no price id can't be bought, and a webhook carrying that
        // price can't be mapped back to a tier — so seats silently wouldn't
        // update. Better to say so at boot than to debug it from a support ticket.
        app.Logger.LogWarning(
            "Stripe: no price configured for {Tiers} — those plans cannot be purchased. " +
            "See docs/trainer-licensing.md.", string.Join(", ", unpricedTiers));
    }
}
else
{
    app.Logger.LogWarning(
        "Stripe: no Stripe:SecretKey configured — trainer licences will stay on the free tier " +
        "and no checkout or webhook handling will work. See docs/trainer-licensing.md.");
}

// RevenueCat. Unlike Stripe there's no SDK to configure — the webhook secret
// is read per-request by RevenueCatService, this is just the boot-time
// visibility into whether it's set at all.
if (string.IsNullOrWhiteSpace(builder.Configuration["RevenueCat:WebhookAuthHeader"]))
{
    app.Logger.LogWarning(
        "RevenueCat: no RevenueCat:WebhookAuthHeader configured — every RevenueCat webhook will " +
        "be rejected, so a user's own app-store purchase can never be recognised server-side. " +
        "A user with no trainer stays on the default tracked nutrients with no way to choose " +
        "their own, even if they're actually a paying subscriber.");
}

// Chat attachment storage — which store actually got registered above, not
// just whether the setting was present. The deploy warning at mint-config
// time only ever said the four R2 values were missing; it never said what
// the API decided to boot with, and an unrecognised Attachments:Provider
// value (a typo, wrong case before this became case-insensitive, a stray
// space) silently fell back to disabled with nothing anywhere to say so.
switch (attachmentsProvider)
{
    case "r2":
        app.Logger.LogInformation("Chat attachments: R2 store configured (bucket {Bucket}).",
            builder.Configuration["Attachments:R2:Bucket"]);
        break;
    case "local":
        app.Logger.LogInformation(
            "Chat attachments: local disk store configured — dev/E2E only, never production.");
        break;
    default:
        app.Logger.LogWarning(
            "Chat attachments: no store configured (Attachments:Provider={Provider}) — chat works, " +
            "and the capabilities endpoint correctly reports the attach affordance disabled. " +
            "See docs/chat-attachments.md.", attachmentsProvider ?? "(unset)");
        break;
}

// ── Middleware pipeline ──────────────────────────────────────
if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

// First, so everything after it (the rate limiter above all) sees the client's address.
app.UseCloudRunClientAddress(ClientAddress.OnCloudRun);
app.UseSecurityHeaders();
// Times everything below it: auth, the rate limiter, the controller, the queries.
app.UseServerTiming();
// After the security headers (written on start, so a handled 500 keeps them), before
// everything that can fail or answer without a body (routing, auth, the rate limiter).
app.UseApiErrorShapes(app.Environment);
app.UseHttpsRedirection();
app.UseApiResponseCompression();
app.UseRouting();
app.UseCors("AllowFlutter");
app.UseAuthentication();
app.UseAuthorization();
app.UseRateLimiter();
// After authentication, so the request's caller is known; around the endpoints, so it runs
// once the controller is done.
app.UseMiddleware<LiveUpdateMiddleware>();
app.MapControllers();
app.MapHub<ChatHub>("/hubs/chat").RequireAuthorization();


app.Run();