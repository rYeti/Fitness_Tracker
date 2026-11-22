# Trainer–client relationship — spec

Prefix `REL` · Status: as-built 2026-11-22 · Code: API `Controllers/TrainerClientController.cs`, `Services/TrainerClientService.cs`, `Repositories/TrainerClientRepository.cs`, `Models/TrainerClient.cs`; app `lib/feature/trainer/presentation/view/join_trainer_screen.dart`, console `invite_client_sheet.dart`, `pendingInviteCode`, `_handleDeepLink`

## 1. Purpose
How a trainer and a client become connected (invite code or link), what the connection grants,
and how it ends. Every trainer-facing read and write is checked against it.

## 2. Scope
In: invites (mint, list, revoke), join (code, link, consent), status, remove, the
Active-relationship check. Out: seat counts (`LIC`), what each pane reads (`REVIEW`, `TNUT`, …).

## 3. Domain model
- **TrainerClient** `(Id, TrainerId, ClientId?, Status: Pending|Active|Revoked, InviteCode,
  ExpiresAt (7 days), CreatedAt, AcceptedAt, SharingConsentVersion, TrainerLastReadAt,
  ClientLastReadAt, CheckInDay, CheckInMacro, CheckInQuestionsJson)`.
- A **live invite** is Pending and unexpired — one definition (`LiveInviteAt`), an expression
  both queries and memory run.
- A client has at most one Active trainer.
- **Invite code**: 12 upper-case hex characters (6 random bytes), `^[0-9A-F]{12}$`.

## 4. Requirements

**Invites**
- REL-R1 Only a trainer (`LIC-R2`) SHALL mint an invite; a lapsed trainer SHALL be refused
  (402 `not_entitled`), one at the seat limit refused (409); no licence → 403.
- REL-R2 An invite SHALL expire 7 days after minting; a trainer SHALL be able to revoke an
  unredeemed one to free its seat.
- REL-R3 Join attempts SHALL be rate-limited (`invite`, 10/min).

**Join**
- REL-R4 Accepting SHALL be refused for: no sharing consent (`ConsentRequired`), unknown code,
  expired, self-invite, trainer not entitled, trainer at seat limit (counted excluding this
  invite).
- REL-R5 Accepting SHALL revoke the client's other Active relationships in the same save, and
  clear the old trainer's nutrition targets (`GOAL-R7`).
- REL-R6 The invite link SHALL be an `https` page on the API (`GET
  api/TrainerClient/join-link/{inviteCode}`); it SHALL read nothing (no code lookup, no oracle)
  and 404 anything not shaped like a code, because the code is written into its HTML.
- REL-R7 Off Android, the page SHALL open the web app at `/?invite=CODE` (first
  `Cors:AllowedOrigins` entry); on Android, the app via an intent.
- REL-R8 The link SHALL fill the code, never tick the consent box.
- REL-R9 A link SHALL be held in `pendingInviteCode` until `HomeScreen` (past every gate) opens
  the join screen; never pushed on arrival.

**Access**
- REL-R10 Every trainer-facing endpoint SHALL independently check an Active relationship for the
  client; the console gate is UX only.
- REL-R11 Access to history (photos, measurements, sessions) SHALL be decided at the moment of
  the read; a new trainer inherits history.

**Ending**
- REL-R12 Either party SHALL be able to end the relationship (`DELETE
  api/TrainerClient/{relationshipId}`); it SHALL become Revoked, never deleted, with a
  confirmation step in the UI.
- REL-R13 Ending SHALL clear trainer targets (`GOAL-R7`), remove both sides from the chat group
  (`CHAT-R16`) and tell the trainer's console (`RosterChangedAsync`, an event with no areas).
- REL-R14 Joining SHALL tell the trainer's console the same way.

**Status**
- REL-R15 `GET api/TrainerClient/status` SHALL return the caller's role and relationship,
  `proEndsAt`, `healthConsentRequired` and `emailUnconfirmed`.

## 5. Invariants
- REL-I1 `ChangedDataLog` only sees synced rows, so a roster change is told by hand
  (`docs/plan-copy-roster-and-prices.md`).
- REL-I2 Messengers don't linkify `forgeform://`, and a custom scheme can't reach the store
  (`docs/trainer-invite-links.md`).

## 6. Interfaces
`GET status`, `POST invite`, `DELETE invite/{inviteId}`, `GET invites`, `POST join/{inviteCode}`,
`GET join-link/{inviteCode}` (anonymous), `GET my-clients`, `GET/PUT my-nutrient-pins`,
`DELETE {relationshipId}` — all under `api/TrainerClient`. `JoinTrainerScreen`,
`InviteClientSheet`.

## 7. Non-functional
- The join page sends no third-party request and writes no access log.

## 8. Acceptance criteria
- Given a trainer who downgraded after minting, redeeming the code is refused at the limit
  (REL-R4).
- Given a client with trainer A accepts trainer B, A is Revoked and A's targets are gone
  (REL-R5).
- Given `join-link/<script>`, the page is 404 (REL-R6).

## 9. Open questions
- Q-REL-1 Should the client be told at join what the trainer will see (whole history, photos —
  `Q-PHOTO-1`)? The sharing consent text is the place.

## 10. Sources
`docs/trainer-invite-links.md`, `docs/trainer-licensing.md`, `docs/iphone-web-app.md`,
`docs/plan-copy-roster-and-prices.md`, `docs/implicit-state-machines.md`,
`docs/security-low-findings-data-chat-platform.md`.
