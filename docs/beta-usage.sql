-- Beta usage, one row per person per week (PostgreSQL, production, read-only).
-- See docs/beta-rehearsal-checklist.md and the beta plan: a trainer counts as
-- "active" in a week when they and at least 2 of their clients show up here.
--
-- Edit the two lines marked EDIT, then run. It only reads.

WITH beta_trainers AS (
    SELECT u."Id" AS user_id, u."Email" AS email
    FROM "Users" u
    WHERE lower(u."Email") IN (               -- EDIT: the beta trainers' emails
        'trainer1@example.com',
        'trainer2@example.com'
    )
),
people AS (
    SELECT user_id, user_id AS trainer_id, 'trainer' AS role FROM beta_trainers
    UNION ALL
    SELECT tc."ClientId", tc."TrainerId", 'client'
    FROM "TrainerClients" tc
    JOIN beta_trainers bt ON bt.user_id = tc."TrainerId"
    WHERE tc."Status" = 1                     -- Active
      AND tc."ClientId" IS NOT NULL
),
weeks AS (
    SELECT generate_series(
        date_trunc('week', now() AT TIME ZONE 'UTC') - interval '7 weeks',  -- EDIT: how far back
        date_trunc('week', now() AT TIME ZONE 'UTC'),
        interval '1 week')::date AS week
),
-- Every signal as (user, day, kind). A logged day is stored as the client's
-- local midnight in UTC, so +12 h reads it back as the right calendar day
-- (the same rule as ClientDayWindow.DayOf).
events AS (
    SELECT w."UserId" AS user_id,
           ((sw."ScheduledDate" AT TIME ZONE 'UTC') + interval '12 hours')::date AS day,
           'session' AS kind
    FROM "ScheduledWorkouts" sw
    JOIN "Workouts" w ON w."Id" = sw."WorkoutId"
    WHERE sw."IsCompleted"

    UNION ALL
    SELECT DISTINCT m."UserId",
           ((m."Date" AT TIME ZONE 'UTC') + interval '12 hours')::date,
           'food_day'
    FROM "Meals" m
    WHERE EXISTS (SELECT 1 FROM "MealFoodEntries" e WHERE e."MealId" = m."Id")

    UNION ALL
    SELECT "UserId", ("Date" AT TIME ZONE 'UTC')::date, 'weigh_in' FROM "WeightTrackings"

    UNION ALL
    SELECT "ClientId", ("SubmittedAt" AT TIME ZONE 'UTC')::date, 'check_in' FROM "WeeklyCheckIns"

    UNION ALL
    SELECT "TrainerId", ("ReviewedAt" AT TIME ZONE 'UTC')::date, 'check_in_reviewed'
    FROM "WeeklyCheckIns" WHERE "ReviewedAt" IS NOT NULL

    UNION ALL
    SELECT "SenderId", ("SentAt" AT TIME ZONE 'UTC')::date, 'message' FROM "ChatMessages"

    UNION ALL
    -- A refresh token is issued at sign-in and on every renewal, so a new one
    -- in a week means the app or console was opened that week.
    SELECT "UserId", ("CreatedAt" AT TIME ZONE 'UTC')::date, 'opened' FROM "RefreshTokens"
)
SELECT
    bt.email                                                AS trainer,
    p.role,
    coalesce(nullif(trim(u."FirstName" || ' ' || u."LastName"), ''), u."Email") AS person,
    wk.week                                                 AS week_starting,
    count(*) FILTER (WHERE e.kind = 'opened')               AS opened,
    count(*) FILTER (WHERE e.kind = 'session')              AS sessions,
    count(*) FILTER (WHERE e.kind = 'food_day')             AS food_days,
    count(*) FILTER (WHERE e.kind = 'weigh_in')             AS weigh_ins,
    count(*) FILTER (WHERE e.kind = 'check_in')             AS check_ins,
    count(*) FILTER (WHERE e.kind = 'check_in_reviewed')    AS check_ins_reviewed,
    count(*) FILTER (WHERE e.kind = 'message')              AS messages
FROM people p
JOIN beta_trainers bt ON bt.user_id = p.trainer_id
JOIN "Users" u        ON u."Id" = p.user_id
CROSS JOIN weeks wk
LEFT JOIN events e
       ON e.user_id = p.user_id
      AND e.day >= wk.week
      AND e.day <  wk.week + 7
GROUP BY bt.email, p.role, person, wk.week
ORDER BY bt.email, p.role DESC, person, wk.week;
