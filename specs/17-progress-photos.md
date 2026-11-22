# Progress photos — spec

Prefix `PHOTO` · Status: as-built 2026-11-22 · Code: app `lib/feature/progress_photos/`, `lib/feature/chat/data/image_downscale.dart`; API `Controllers/ProgressPhotoController.cs`, `Services/ProgressPhotoService.cs`, `IChatAttachmentStore` (R2), `GET api/TrainerConsole/{clientId}/photos`

## 1. Purpose
A trainee keeps dated progress photos; their Active trainer can view them.

## 2. Scope
In: upload, list, delete, view, the console strip, account-deletion cleanup.
Out: chat attachments (`CHAT`), avatars (`AVATAR`).

## 3. Domain model
- **ProgressPhoto** `(Id, UserId, TakenAt, CreatedAt)` plus two objects (full image, thumbnail)
  under `progress/{userId:N}/` in the attachment store.
- **Not a synced root**: online only, no drift table, tombstone, data area or trigger.

## 4. Requirements
- PHOTO-R1 Objects SHALL live under `progress/{userId:N}/`, never `chat/` (the 45-day lifecycle
  rule and weekly reaper work on `chat/`).
- PHOTO-R2 Upload SHALL be two presigned PUTs then `POST api/ProgressPhoto`; the create SHALL
  read both objects' real lengths before making a row and delete an oversized one (thumbnail cap
  `Attachments:MaxThumbnailBytes`).
- PHOTO-R3 The app SHALL mint the photo id before the first attempt, so a retry finds its row.
- PHOTO-R4 `TakenAt` SHALL be an instant (not more than one day in the future), parsed with
  `ChatTimestamps.parseInstant` and converted only by the widget.
- PHOTO-R5 A delete SHALL remove both objects before the row.
- PHOTO-R6 Account deletion SHALL list and delete the user's prefix before the user, logging and
  continuing on store failure.
- PHOTO-R7 Access SHALL be the owner's or an Active trainer's at the moment of the read; a
  download URL is a bearer token for 15 minutes.
- PHOTO-R8 The list's `enabled` flag SHALL hide the add action when no store is configured;
  `DisabledChatAttachmentStore` throws, and the API answers 503.
- PHOTO-R9 Photos SHALL be free for everyone (no gate, no paywall line).
- PHOTO-R10 Client Detail's area-driven refresh SHALL skip the photos read; photos refresh on
  focus/reconnect only.
- PHOTO-R11 WHERE iOS, `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription` and
  `NSMicrophoneUsageDescription` SHALL be present.

## 5. Invariants
- PHOTO-I1 Each read mints new signed URLs and `Image.network` caches by URL; an area-driven
  refresh would download the strip again (`docs/trainer-progress-photos.md`).
- PHOTO-I2 Photos are not end-to-end encrypted: a new trainer inherits the whole history.

## 6. Interfaces
`POST api/ProgressPhoto/upload` (mint), `POST api/ProgressPhoto`, `GET api/ProgressPhoto`,
`DELETE api/ProgressPhoto/{id}`; `ProgressPhotosScreen`, `ProgressPhotoViewer`,
`ProgressPhotoProvider`, `ProgressPhotoRepository`.

## 7. Non-functional
- Grid loads up to 200 thumbnails.
- An upload with no row stays in the bucket until account deletion (no orphan sweep, by
  decision).

## 8. Acceptance criteria
- Given an upload larger than the cap, no row exists and the object is gone (PHOTO-R2).
- Given a removed trainer, their next photo read is refused (PHOTO-R7).

## 9. Open questions
- Q-PHOTO-1 Should a client be told, at join, that the trainer will see their whole photo
  history (PHOTO-I2)?
- Q-PHOTO-2 Orphan uploads are kept until account deletion. Is an orphan sweep wanted (storage
  cost, data minimisation)?

## 10. Sources
`docs/trainer-progress-photos.md`, `docs/chat-attachments.md`.
