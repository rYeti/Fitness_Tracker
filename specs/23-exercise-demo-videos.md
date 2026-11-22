# Exercise demo videos — spec

Prefix `DEMO` · Status: as-built 2026-11-22 · Code: API `Controllers/ExerciseMediaController.cs`, `Services/ExerciseMediaService.cs`, `Models/TrainerExerciseMedia.cs`; app `lib/feature/exercise_demo/`, console `exercise_demo_editor.dart`, `exercise_demo_provider.dart`

## 1. Purpose
A trainer attaches their own demonstration video (and coaching cues) to an exercise; their
clients watch it from the workout.

## 2. Scope
In: upload, confirm, replace, cues, delete, the client's list and playback.
Out: built-in exercise pictures (`GYM-R4`).

## 3. Domain model
- **TrainerExerciseMedia** `(TrainerId, ExerciseId (no FK), ObjectKey, ContentType, ByteLength,
  DurationMs, Width, Height, Cues?, ConfirmedAt?)`, objects under `exercise-media/`.
- Unique index on (trainer, exercise) filtered to confirmed rows.

## 4. Requirements
- DEMO-R1 Videos SHALL be plaintext (stream and seek); the authorization check before every
  presigned URL SHALL be the whole security model.
- DEMO-R2 Only the owning trainer SHALL write; rows SHALL be loaded by id *and* `TrainerId`.
- DEMO-R3 A client SHALL reach a video only through their one Active trainer; everyone else SHALL
  get 404, never 403.
- DEMO-R4 No URL SHALL outlive 15 minutes.
- DEMO-R5 A video SHALL be keyed by (trainer, exercise), never a column on the shared `Exercise`.
- DEMO-R6 A replacement SHALL wait unconfirmed beside the live video and swap in one transaction
  on confirm.
- DEMO-R7 Writes (mint, confirm, cues, delete) SHALL require `TrainerLicence.GrantsPro`
  (`RequireEntitledLicenceFilter`); a lapsed trainer SHALL be read-only (deletes included) and
  nothing SHALL be deleted for lapsing.
- DEMO-R8 The app SHALL check a picked video (`demo_video_check.dart`) before upload.
- DEMO-R9 `capabilities` SHALL tell the console whether a store is configured.

## 5. Invariants
- DEMO-I1 Chat's E2E blob can't stream or seek, so demos are deliberately not encrypted
  (`docs/exercise-demo-videos.md`).

## 6. Interfaces
`api/exercise-media`: `GET capabilities`, `GET mine`, `GET for-me`, `POST` (mint),
`POST {id}/confirm`, `PUT {id}/cues`, `DELETE {id}`, `GET {id}/url`. App: `ExerciseDemoSheet`,
`DemoVideoPlayer`, `ClientDemoProvider`; console `ExerciseDemoEditor`.

## 7. Non-functional
Presigned, 15 minutes; size and duration limits per `demo_video_check.dart`.

## 8. Acceptance criteria
- Given another trainer's video id, `GET {id}/url` is 404 (DEMO-R3).
- Given a replacement uploaded but not confirmed, clients still see the old video (DEMO-R6).

## 9. Open questions
- Q-DEMO-1 Demo videos need a paid licence to write. Should "Exercise demo videos" appear on the
  trainer plan comparison (licence screen / website), like Pro features on the paywall?

## 10. Sources
`docs/exercise-demo-videos.md`.
