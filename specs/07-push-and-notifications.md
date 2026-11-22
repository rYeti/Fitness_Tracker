# Push & notifications — spec

Prefix `PUSH` · Status: as-built 2026-11-22 · Code: API `Controllers/DeviceTokenController.cs`, `Services/PushNotificationService.cs`, `FirebasePushSender.cs`, `DisabledPushSender.cs`, `ChatPushDispatcher.cs`; app `lib/core/services/{push_service,push_messages,notification_service,plan_end_reminder}.dart`, `feature/chat/data/chat_push_decoder.dart`

## 1. Purpose
Tell a user something happened while they weren't looking — a chat message, or that someone
else changed their data — and remind them of things they scheduled (plan running out,
check-in due), without leaking content to Google or Apple.

## 2. Scope
In: FCM device tokens, the push types, how a push is handled in foreground and background,
local scheduled notifications, the notification permission.
Out: chat message content and decryption (`CHAT`), what a pull does (`SYNC`).

## 3. Domain model
- `DeviceToken` `(UserId, Token, Platform: Android|IOs|Web, CreatedAt, LastSeenAt)`;
  pruned when unseen 90 days (`AUTH-R24`).
- Push types (`PushMessageType`): `chat_message`, `sync_requested`, unknown.
- Local notifications: plan-end reminder (`armPlanEndReminder`), check-in reminders.

## 4. Requirements
- PUSH-R1 Every server push SHALL be data-only; the device SHALL decide by `type` whether to
  draw anything (`push_messages.dart`). A type the build doesn't know SHALL do nothing.
- PUSH-R2 A chat push SHALL carry no plaintext; the device SHALL decrypt and write the
  notification itself.
- PUSH-R3 WHEN someone else writes a user's data, the API SHALL send that user a collapsed
  `{type: "sync_requested"}` after the change commits.
- PUSH-R4 WHEN `sync_requested` arrives in the foreground, the app SHALL pull at once,
  skipping the two-minute interval but never the lease, waiting for a pull in flight rather
  than joining it. In the background it SHALL do nothing and show nothing.
- PUSH-R5 Token deletes SHALL be scoped to the caller (`DELETE api/DeviceToken/{token}`).
- PUSH-R6 The notification permission SHALL be asked at sign-in, not at startup.
- PUSH-R7 The google-services plugin SHALL be applied conditionally on the config file
  existing; Google's console Gradle steps SHALL NOT be followed.
- PUSH-R8 WHERE Firebase isn't configured, the API SHALL use `DisabledPushSender` and the app
  SHALL fall back to foreground polling (`SYNC-R3`).
- PUSH-R9 Local reminders SHALL be one-off notifications at absolute instants, never a weekly
  repeat (`tz.local` is UTC in this app); the plan-end reminder SHALL be armed from the
  database by `armPlanEndReminder`, never scheduled once.
- PUSH-R10 The chat push send SHALL NOT be awaited by the message send.

## 5. Invariants
- PUSH-I1 Applying the google-services plugin unconditionally breaks builds without the file
  (`docs/push-notifications.md`).
- PUSH-I2 A background pull holds the sync lease past the OS's window and blocks the next
  launch's sync (`push_messages.dart`).

## 6. Interfaces
`POST api/DeviceToken`, `DELETE api/DeviceToken/{token}`; `PushService`,
`NotificationService`, `handleForegroundPush`.

## 7. Non-functional
- Secrets: `FCM_SERVICE_ACCOUNT_BASE64`, `FCM_PROJECT_ID` (base64 because `gcloud` splits
  env vars on commas).
- iPhone in a browser gets no notifications (`docs/iphone-web-app.md`).

## 8. Acceptance criteria
- Given a trainer edits a client's plan, the client's foreground app pulls within seconds
  and shows nothing (PUSH-R3, PUSH-R4).
- Given an unknown push type, nothing is drawn (PUSH-R1).

## 9. Open questions
- Q-PUSH-1 Is there an iOS native app on the roadmap (APNs setup, `Info.plist` strings exist
  for camera/photos)? Today iPhone users are served by the web app only.

## 10. Sources
`docs/push-notifications.md`, `docs/chat-architecture.md` part three,
`docs/chat-encryption.md`, `docs/sync-architecture.md` part four,
`docs/trainer-plan-schedules.md`, `docs/trainer-weekly-check-in.md`.
