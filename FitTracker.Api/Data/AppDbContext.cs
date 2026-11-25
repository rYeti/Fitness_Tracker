using FitTracker.Api.Models;
using FitTracker.Api.Services;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Data;

/// <summary>Entity Framework Core database context for the FitTracker application.</summary>
public class AppDbContext : DbContext
{
    /// <summary>Initialises a new instance of <see cref="AppDbContext"/> with the given options.</summary>
    /// <param name="options">The options used to configure the context.</param>
    /// <param name="changedData">The request's record of whose data it changed, which the
    /// live updates are sent from once the request is done (docs/sync-architecture.md, part
    /// four). The API's contexts get the request's own from DI; a context built without one —
    /// a test's, or one opened for work off the request — records nothing.</param>
    public AppDbContext(DbContextOptions<AppDbContext> options, ChangedDataLog? changedData = null) : base(options)
    {
        ChangedData = changedData;
    }

    /// <summary>Where this context's writes record whose data they changed; null when
    /// nobody is listening.</summary>
    internal ChangedDataLog? ChangedData { get; }

    /// <summary>The users table.</summary>
    public DbSet<User> Users { get; set; }

    /// <summary>The weight tracking entries table.</summary>
    public DbSet<WeightTracking> WeightTrackings { get; set; }

    /// <summary>The body measurement entries table.</summary>
    public DbSet<BodyMeasurement> BodyMeasurements { get; set; }

    /// <summary>The progress photo rows table. Not a synced root: see <see cref="ProgressPhoto"/>.</summary>
    public DbSet<ProgressPhoto> ProgressPhotos { get; set; }

    /// <summary>The exercises table.</summary>
    public DbSet<Exercise> Exercise { get; set; }

    /// <summary>The workout templates table.</summary>
    public DbSet<Workout> Workouts { get; set; }

    /// <summary>The workout exercise entries table.</summary>
    public DbSet<WorkoutExercise> WorkoutExercises { get; set; }

    /// <summary>The workout set templates table.</summary>
    public DbSet<WorkoutSetTemplate> WorkoutSetTemplates { get; set; }

    /// <summary>The workout plans table.</summary>
    public DbSet<WorkoutPlan> WorkoutPlans { get; set; }

    /// <summary>The workout plan membership join table.</summary>
    public DbSet<WorkoutPlanWorkout> WorkoutPlanWorkouts { get; set; }

    /// <summary>The scheduled workout occurrences table.</summary>
    public DbSet<ScheduledWorkout> ScheduledWorkouts { get; set; }

    /// <summary>The scheduled workout exercise entries table.</summary>
    public DbSet<ScheduledWorkoutExercise> ScheduledWorkoutExercises { get; set; }

    /// <summary>The performed workout sets table.</summary>
    public DbSet<WorkoutSet> WorkoutSets { get; set; }

    /// <summary>The food item library table.</summary>
    public DbSet<FoodItem> FoodItems { get; set; }

    /// <summary>The meal log entries table.</summary>
    public DbSet<Meal> Meals { get; set; }

    /// <summary>The meal-to-food-item join table.</summary>
    public DbSet<MealFoodEntry> MealFoodEntries { get; set; }

    /// <summary>The per-user app settings table.</summary>
    public DbSet<UserSettings> UserSettings { get; set; }

    /// <summary>The meal templates table.</summary>
    public DbSet<MealTemplate> MealTemplates { get; set; }

    /// <summary>The meal template items table.</summary>
    public DbSet<MealTemplateItem> MealTemplateItems { get; set; }

    /// <summary>A trainer's console library of meals to send to clients; not a synced table.</summary>
    public DbSet<TrainerMealTemplate> TrainerMealTemplates { get; set; }

    /// <summary>Workout programmes: the trainer's own library (<c>TrainerId</c> set) and
    /// built-in templates (<c>TrainerId</c> null). See docs/trainer-programme-library.md.</summary>
    public DbSet<WorkoutPlanTemplate> WorkoutPlanTemplates { get; set; }

    /// <summary>The days of each programme.</summary>
    public DbSet<WorkoutPlanTemplateDay> WorkoutPlanTemplateDays { get; set; }

    /// <summary>The exercises of each programme day.</summary>
    public DbSet<WorkoutPlanTemplateExercise> WorkoutPlanTemplateExercises { get; set; }

    /// <summary>Trainer–client relationships.</summary>
    public DbSet<TrainerClient> TrainerClients { get; set; }

    /// <summary>Trainer plans: seat limits and Pro entitlement.</summary>
    public DbSet<TrainerLicence> TrainerLicences { get; set; }

    /// <summary>Password reset tokens table.</summary>
    public DbSet<PasswordResetToken> PasswordResetTokens { get; set; }
    public DbSet<EmailChangeToken> EmailChangeTokens { get; set; }

    /// <summary>Links that confirm a user's address (issue #200); hashes only.</summary>
    public DbSet<EmailConfirmationToken> EmailConfirmationTokens { get; set; }

    /// <summary>Refresh tokens table.</summary>
    public DbSet<RefreshToken> RefreshTokens { get; set; }

    public DbSet<ChatMessage> ChatMessages { get; set; }

    public DbSet<ChatAttachment> ChatAttachments { get; set; }

    public DbSet<UserChatKey> UserChatKeys { get; set; }

    /// <summary>Push registration tokens, one row per signed-in device.</summary>
    public DbSet<DeviceToken> DeviceTokens { get; set; }

    /// <summary>Which nutrients a trainer has pinned to track, per client —
    /// Nutrition tab "Tracked nutrients".</summary>
    public DbSet<TrainerNutrientPin> TrainerNutrientPins { get; set; }
    public DbSet<TrainerExerciseMedia> TrainerExerciseMedia { get; set; }

    /// <summary>Clients' weekly check-ins. Online-only — see
    /// docs/trainer-weekly-check-in.md.</summary>
    public DbSet<WeeklyCheckIn> WeeklyCheckIns { get; set; }
    public DbSet<TrainerCheckInForm> TrainerCheckInForms { get; set; }

    /// <summary>Which nutrients a user with no trainer has pinned to track for
    /// themselves — the self-service counterpart to <see cref="TrainerNutrientPins"/>.</summary>
    public DbSet<UserNutrientPin> UserNutrientPins { get; set; }

    /// <summary>A user's own app-store subscription, as reported by RevenueCat.</summary>
    public DbSet<RevenueCatSubscription> RevenueCatSubscriptions { get; set; }

    /// <summary>The server's record of every synced row it deleted, for the changes feed.
    /// See docs/sync-architecture.md, part three.</summary>
    public DbSet<SyncTombstone> SyncTombstones { get; set; }

    /// <summary>Registers the change tracking the sync feed relies on.</summary>
    /// <remarks>
    /// Here rather than in <c>Program.cs</c> so that every context gets it, however it was
    /// built — the app's, the test fixture's, a second one a test opens mid-call. A context
    /// without it saves changes the feed then never sends, and nothing would fail.
    /// </remarks>
    protected override void OnConfiguring(DbContextOptionsBuilder optionsBuilder)
    {
        optionsBuilder.AddInterceptors(SyncChangeInterceptor.Instance, ServerTiming.DbTime.Instance);
    }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<User>(entity =>
        {
            entity.HasKey(u => u.Id);
            entity.HasIndex(u => u.Email).IsUnique();
            entity.HasIndex(u => u.UserName).IsUnique();
            entity.Property(u => u.HealthConsentVersion).HasMaxLength(32);
        });

        modelBuilder.Entity<WeightTracking>(entity =>
        {
            entity.HasKey(w => w.Id);
            entity.HasOne(w => w.User)
                  .WithMany()
                  .HasForeignKey(w => w.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            // The changes feed: this user's rows changed since a cursor.
            entity.HasIndex(w => new { w.UserId, w.UpdatedAt });
        });

        modelBuilder.Entity<BodyMeasurement>(entity =>
        {
            entity.HasKey(m => m.Id);
            entity.HasOne(m => m.User)
                  .WithMany()
                  .HasForeignKey(m => m.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            // The changes feed: this user's rows changed since a cursor.
            entity.HasIndex(m => new { m.UserId, m.UpdatedAt });
        });

        modelBuilder.Entity<ProgressPhoto>(entity =>
        {
            entity.HasKey(p => p.Id);
            entity.HasOne(p => p.User)
                  .WithMany()
                  .HasForeignKey(p => p.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            // The list: this user's photos, newest first.
            entity.HasIndex(p => new { p.UserId, p.TakenAt });
        });

        modelBuilder.Entity<Exercise>(entity =>
        {
            entity.HasKey(e => e.Id);
            entity.HasOne(e => e.User).WithMany().HasForeignKey(e => e.UserId).IsRequired(false).OnDelete(DeleteBehavior.Cascade);
            // The changes feed: this user's rows changed since a cursor.
            entity.HasIndex(e => new { e.UserId, e.UpdatedAt });
        });

        modelBuilder.Entity<Workout>(entity =>
        {
            entity.HasKey(w => w.Id);
            entity.HasOne(w => w.User)
                  .WithMany()
                  .HasForeignKey(w => w.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            // The changes feed: this user's rows changed since a cursor.
            entity.HasIndex(w => new { w.UserId, w.UpdatedAt });
        });

        modelBuilder.Entity<WorkoutExercise>(entity =>
        {
            entity.HasKey(we => we.Id);
            entity.HasOne(we => we.Workout)
                  .WithMany(w => w.Exercises)
                  .HasForeignKey(we => we.WorkoutId)
                  .OnDelete(DeleteBehavior.Cascade);
            // ExerciseId is an opaque client-side identifier — no FK to the Exercise table
            // because exercises are seeded locally on the client and may not exist in the API.
        });

        modelBuilder.Entity<WorkoutSetTemplate>(entity =>
        {
            entity.HasKey(t => t.Id);
            entity.HasOne(t => t.WorkoutExercise)
                  .WithMany(we => we.SetTemplates)
                  .HasForeignKey(t => t.WorkoutExerciseId)
                  .OnDelete(DeleteBehavior.Cascade);
        });

        modelBuilder.Entity<WorkoutPlan>(entity =>
        {
            entity.HasKey(p => p.Id);
            entity.HasOne(p => p.User)
                  .WithMany()
                  .HasForeignKey(p => p.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            // The changes feed: this user's rows changed since a cursor.
            entity.HasIndex(p => new { p.UserId, p.UpdatedAt });
        });

        modelBuilder.Entity<WorkoutPlanTemplate>(entity =>
        {
            entity.HasKey(t => t.Id);
            // A trainer's library goes with their account. TrainerId is null for built-in
            // rows, which no user owns, so the relationship is optional.
            entity.HasOne<User>()
                  .WithMany()
                  .HasForeignKey(t => t.TrainerId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasIndex(t => t.TrainerId);
        });

        modelBuilder.Entity<WorkoutPlanTemplateDay>(entity =>
        {
            entity.HasKey(d => d.Id);
            entity.HasOne(d => d.Template)
                  .WithMany(t => t.Days)
                  .HasForeignKey(d => d.TemplateId)
                  .OnDelete(DeleteBehavior.Cascade);
        });

        modelBuilder.Entity<WorkoutPlanTemplateExercise>(entity =>
        {
            entity.HasKey(e => e.Id);
            entity.HasOne(e => e.Day)
                  .WithMany(d => d.Exercises)
                  .HasForeignKey(e => e.DayId)
                  .OnDelete(DeleteBehavior.Cascade);
        });

        modelBuilder.Entity<WorkoutPlanWorkout>(entity =>
        {
            entity.HasKey(pw => pw.Id);
            entity.HasOne(pw => pw.WorkoutPlan)
                  .WithMany(p => p.PlanWorkouts)
                  .HasForeignKey(pw => pw.PlanId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasOne(pw => pw.Workout)
                  .WithMany(w => w.PlanWorkouts)
                  .HasForeignKey(pw => pw.WorkoutId)
                  .OnDelete(DeleteBehavior.Cascade);
        });

        modelBuilder.Entity<ScheduledWorkout>(entity =>
        {
            entity.HasKey(sw => sw.Id);
            entity.HasOne(sw => sw.Workout)
                  .WithMany()
                  .HasForeignKey(sw => sw.WorkoutId)
                  .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne(sw => sw.WorkoutPlan)
                  .WithMany(p => p.ScheduledWorkouts)
                  .HasForeignKey(sw => sw.WorkoutPlanId)
                  .OnDelete(DeleteBehavior.SetNull);
            // Every trainer-facing read of a client's sessions joins Workouts (filtered by
            // UserId) and then range-scans the date. The convention index is on WorkoutId
            // alone, which leaves the date range filtering every session the client has ever
            // logged.
            entity.HasIndex(sw => new { sw.WorkoutId, sw.ScheduledDate });
            // The changes feed. A session has no owner column of its own — it belongs to
            // whoever owns its workout — so the feed joins the user's workouts and then
            // range-scans each one's sessions by when they changed.
            entity.HasIndex(sw => new { sw.WorkoutId, sw.UpdatedAt });
        });

        modelBuilder.Entity<ScheduledWorkoutExercise>(entity =>
        {
            entity.HasKey(se => se.Id);
            entity.HasOne(se => se.ScheduledWorkout)
                  .WithMany(sw => sw.Exercises)
                  .HasForeignKey(se => se.ScheduledWorkoutId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasOne(se => se.WorkoutExercise)
                  .WithMany(we => we.ScheduledExercises)
                  .HasForeignKey(se => se.WorkoutExerciseId)
                  .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<WorkoutSet>(entity =>
        {
            entity.HasKey(s => s.Id);
            entity.HasOne(s => s.ScheduledWorkoutExercise)
                  .WithMany(se => se.Sets)
                  .HasForeignKey(s => s.ScheduledWorkoutExerciseId)
                  .OnDelete(DeleteBehavior.Cascade);
        });

        modelBuilder.Entity<FoodItem>(entity =>
        {
            entity.HasKey(f => f.Id);
            entity.HasOne(f => f.User)
                  .WithMany()
                  .HasForeignKey(f => f.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            // The changes feed: this user's rows changed since a cursor.
            entity.HasIndex(f => new { f.UserId, f.UpdatedAt });
        });

        modelBuilder.Entity<Meal>(entity =>
        {
            entity.HasKey(m => m.Id);
            entity.HasOne(m => m.User)
                  .WithMany()
                  .HasForeignKey(m => m.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            // The nutrition summary reads a seven-day window for one user; this is exactly
            // the pair it filters on.
            entity.HasIndex(m => new { m.UserId, m.Date });
            // The changes feed: this user's rows changed since a cursor.
            entity.HasIndex(m => new { m.UserId, m.UpdatedAt });
            // FoodItemId is an opaque client-side reference — no FK enforced
        });

        modelBuilder.Entity<MealFoodEntry>(entity =>
        {
            entity.HasKey(e => e.Id);
            entity.HasOne(e => e.Meal)
                  .WithMany(m => m.FoodEntries)
                  .HasForeignKey(e => e.MealId)
                  .OnDelete(DeleteBehavior.Cascade);
            // FoodItemId is an opaque client-side reference — no FK enforced
        });

        modelBuilder.Entity<UserSettings>(entity =>
        {
            entity.HasKey(s => s.Id);
            entity.HasOne(s => s.User)
                  .WithMany()
                  .HasForeignKey(s => s.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasIndex(s => s.UserId).IsUnique(); // one settings row per user
            // No (UserId, UpdatedAt) index for the changes feed: the unique index above
            // already narrows a user's settings to one row, so a second would be pure
            // write cost.
        });

        modelBuilder.Entity<MealTemplate>(entity =>
        {
            entity.HasKey(t => t.Id);
            entity.HasOne(t => t.User)
                  .WithMany()
                  .HasForeignKey(t => t.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            // The changes feed: this user's rows changed since a cursor.
            entity.HasIndex(t => new { t.UserId, t.UpdatedAt });
        });

        modelBuilder.Entity<MealTemplateItem>(entity =>
        {
            entity.HasKey(i => i.Id);
            entity.HasOne(i => i.Template)
                  .WithMany(t => t.Items)
                  .HasForeignKey(i => i.TemplateId)
                  .OnDelete(DeleteBehavior.Cascade);
            // FoodId is an opaque client-side reference — no FK enforced
        });

        modelBuilder.Entity<TrainerMealTemplate>(entity =>
        {
            entity.HasKey(t => t.Id);
            // A trainer's library goes with their account.
            entity.HasOne<User>()
                  .WithMany()
                  .HasForeignKey(t => t.TrainerId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasIndex(t => t.TrainerId);
            entity.Property(t => t.Name).HasMaxLength(200);
            entity.Property(t => t.Description).HasMaxLength(2000);
            entity.Property(t => t.Category).HasMaxLength(50);
        });

        modelBuilder.Entity<TrainerClient>(entity =>
        {
            entity.HasKey(t => t.Id);
            entity.HasOne(t => t.Trainer)
                  .WithMany()
                  .HasForeignKey(t => t.TrainerId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasOne(t => t.Client)
                  .WithMany()
                  .HasForeignKey(t => t.ClientId)
                  .IsRequired(false)
                  .OnDelete(DeleteBehavior.Restrict);
            entity.HasIndex(t => t.InviteCode).IsUnique();
            // Both the roster read and the seat count filter on exactly this pair.
            entity.HasIndex(t => new { t.TrainerId, t.Status });
            entity.Property(t => t.SharingConsentVersion).HasMaxLength(32);
            entity.Property(t => t.CheckInMacro).HasMaxLength(16).HasDefaultValue(CheckIns.CheckInMacros.Protein);
        });

        modelBuilder.Entity<TrainerLicence>(entity =>
        {
            entity.HasKey(l => l.Id);
            entity.HasOne(l => l.Trainer)
                  .WithMany()
                  .HasForeignKey(l => l.TrainerId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasIndex(l => l.TrainerId).IsUnique(); // one licence row per trainer
            entity.HasIndex(l => l.StripeSubscriptionId); // webhook lookup path
        });

        modelBuilder.Entity<ChatMessage>(entity =>
        {
            entity.HasKey(m => m.Id);
            entity.HasOne(m => m.TrainerClient)
                  .WithMany()
                  .HasForeignKey(m => m.TrainerClientId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasIndex(m => new { m.TrainerClientId, m.SentAt });
        });

        modelBuilder.Entity<ChatAttachment>(entity =>
        {
            entity.HasKey(a => a.Id);
            entity.HasOne(a => a.TrainerClient)
                  .WithMany()
                  .HasForeignKey(a => a.TrainerClientId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasIndex(a => a.TrainerClientId);
            // The reaper's own query shape: uncommitted rows past their grace
            // period. See docs/chat-attachments.md §A.5.
            entity.HasIndex(a => new { a.CommittedAt, a.CreatedAt });
        });

        modelBuilder.Entity<TrainerExerciseMedia>(entity =>
        {
            entity.HasKey(m => m.Id);
            entity.HasOne(m => m.Trainer)
                  .WithMany()
                  .HasForeignKey(m => m.TrainerId)
                  .OnDelete(DeleteBehavior.Cascade);
            // ExerciseId has no foreign key: it is a built-in or the trainer's own exercise,
            // and exercises can be seeded outside EF (see WorkoutExercise.ExerciseId).
            entity.Property(m => m.ObjectKey).HasMaxLength(200).IsRequired();
            entity.Property(m => m.ContentType).HasMaxLength(32).IsRequired();
            entity.Property(m => m.Cues).HasMaxLength(500);
            entity.HasIndex(m => m.ObjectKey).IsUnique();
            // One live video per (trainer, exercise). Filtered so a replacement can sit beside
            // the current video, unconfirmed, until its bytes are verified; only then does
            // confirming swap them in one transaction. See docs/exercise-demo-videos.md.
            entity.HasIndex(m => new { m.TrainerId, m.ExerciseId })
                  .IsUnique()
                  .HasFilter("\"ConfirmedAt\" IS NOT NULL");
            // The reaper's query shape: unconfirmed rows past their grace period.
            entity.HasIndex(m => new { m.ConfirmedAt, m.CreatedAt });
        });

        modelBuilder.Entity<UserChatKey>(entity =>
        {
            entity.HasKey(k => k.Id);
            entity.HasOne(k => k.User)
                  .WithMany()
                  .HasForeignKey(k => k.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            // One row per device, not per user — the whole point of this
            // table's redesign. See docs/chat-multi-device-keys.md.
            entity.HasIndex(k => new { k.UserId, k.DeviceId }).IsUnique();
            // The cap's eviction query: this user's devices, oldest-seen first.
            entity.HasIndex(k => new { k.UserId, k.LastSeenAt });
        });

        modelBuilder.Entity<PasswordResetToken>(entity =>
        {
            entity.HasKey(t => t.Id);
            entity.HasOne(t => t.User)
                  .WithMany()
                  .HasForeignKey(t => t.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasIndex(t => t.Token).IsUnique();
        });

        modelBuilder.Entity<EmailConfirmationToken>(entity =>
        {
            entity.HasKey(t => t.Id);
            entity.HasOne(t => t.User)
                  .WithMany()
                  .HasForeignKey(t => t.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasIndex(t => t.Token).IsUnique();
            // The resend budget counts a user's recent links.
            entity.HasIndex(t => new { t.UserId, t.CreatedAt });
        });

        modelBuilder.Entity<EmailChangeToken>(entity =>
        {
            entity.HasKey(t => t.Id);
            entity.Property(t => t.NewEmail).HasMaxLength(254);
            entity.HasOne(t => t.User)
                  .WithMany()
                  .HasForeignKey(t => t.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasIndex(t => t.Token).IsUnique();
        });

        modelBuilder.Entity<RefreshToken>(entity =>
        {
            entity.HasKey(t => t.Id);
            entity.HasOne(t => t.User)
                  .WithMany()
                  .HasForeignKey(t => t.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasIndex(t => t.TokenHash).IsUnique();
        });

        modelBuilder.Entity<DeviceToken>(entity =>
        {
            entity.HasKey(d => d.Id);
            entity.HasOne(d => d.User)
                  .WithMany()
                  .HasForeignKey(d => d.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            // Unique on the token, not on (user, token): a registration token
            // identifies an app install, and an install serves one account at a
            // time. The uniqueness is what makes re-registering after a user
            // switch move the row instead of leaving the previous user's
            // messages going to that phone.
            entity.HasIndex(d => d.Token).IsUnique();
            entity.HasIndex(d => d.UserId);
        });

        modelBuilder.Entity<WeeklyCheckIn>(entity =>
        {
            entity.HasKey(c => c.Id);
            entity.HasOne(c => c.Trainer)
                  .WithMany()
                  .HasForeignKey(c => c.TrainerId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasOne(c => c.Client)
                  .WithMany()
                  .HasForeignKey(c => c.ClientId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.Property(c => c.Note).HasMaxLength(CheckIns.CheckInWeeks.NoteMaxLength);
            // One answer per client per week. The submit path checks first and answers 409,
            // but two taps racing each other both pass that check; this is what stops the
            // second from becoming a second row.
            entity.HasIndex(c => new { c.TrainerId, c.ClientId, c.WeekEnding }).IsUnique();
            // The dashboard's "to review" count.
            entity.HasIndex(c => new { c.TrainerId, c.ReviewedAt });
        });

        modelBuilder.Entity<TrainerCheckInForm>(entity =>
        {
            entity.HasKey(f => f.TrainerId);
            entity.HasOne(f => f.Trainer)
                  .WithMany()
                  .HasForeignKey(f => f.TrainerId)
                  .OnDelete(DeleteBehavior.Cascade);
        });

        modelBuilder.Entity<TrainerNutrientPin>(entity =>
        {
            entity.HasKey(p => p.Id);
            entity.HasOne(p => p.Trainer)
                  .WithMany()
                  .HasForeignKey(p => p.TrainerId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasOne(p => p.Client)
                  .WithMany()
                  .HasForeignKey(p => p.ClientId)
                  .OnDelete(DeleteBehavior.Cascade);
            // The read path fetches by (trainer, client); the write path
            // replaces the whole set for that pair in one statement, so the
            // constraint doubles as what stops a re-applied write from ever
            // producing two rows for the same nutrient.
            entity.HasIndex(p => new { p.TrainerId, p.ClientId, p.NutrientKey })
                  .IsUnique();
        });

        modelBuilder.Entity<UserNutrientPin>(entity =>
        {
            entity.HasKey(p => p.Id);
            entity.HasOne(p => p.User)
                  .WithMany()
                  .HasForeignKey(p => p.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            // Mirrors TrainerNutrientPin's constraint, one axis narrower: the
            // write path replaces the whole set for this user in one
            // statement, so this is what stops a re-applied write from ever
            // producing two rows for the same nutrient.
            entity.HasIndex(p => new { p.UserId, p.NutrientKey }).IsUnique();
        });

        modelBuilder.Entity<SyncTombstone>(entity =>
        {
            entity.HasKey(t => t.Id);
            // Deleting an account deletes its tombstones with everything else; there is
            // no device left to tell.
            entity.HasOne(t => t.User)
                  .WithMany()
                  .HasForeignKey(t => t.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.Property(t => t.EntityType).HasMaxLength(32);
            // The changes feed: this user's deletes since a cursor.
            entity.HasIndex(t => new { t.UserId, t.DeletedAt });
            // A create refusing an id this user deleted (ClientIds, 410).
            entity.HasIndex(t => new { t.UserId, t.EntityId });
        });

        modelBuilder.Entity<RevenueCatSubscription>(entity =>
        {
            entity.HasKey(s => s.Id);
            entity.HasOne(s => s.User)
                  .WithMany()
                  .HasForeignKey(s => s.UserId)
                  .OnDelete(DeleteBehavior.Cascade);
            entity.HasIndex(s => s.UserId).IsUnique(); // one subscription row per user
        });
    }
}
