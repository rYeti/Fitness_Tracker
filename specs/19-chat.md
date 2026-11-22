# Chat — spec

Prefix `CHAT` · Status: as-built 2026-11-22 · Code: API `Hubs/ChatHub.cs`, `Controllers/{Chat,ChatKey,ChatAttachment}Controller.cs`, `Services/{ChatService,ChatAttachmentService,ChatAttachmentReaper,ChatConnections,ChatPushDispatcher,R2ChatAttachmentStore,LocalDiskChatAttachmentStore}.cs`; app `lib/feature/chat/`, `lib/core/database/tables/chat_outbox_table.dart`, console `messages_screen.dart`

## 1. Purpose
End-to-end encrypted messaging between a trainer and each Active client, with photo, video,
voice-note, audio and document attachments, delivered live over SignalR and by push.

## 2. Scope
In: keys and their pinning, encryption, the hub and its groups, send/replay/outbox, history and
catch-up, read marks, attachments, chat push content, the Messages screen and coach chat.
Out: push transport (`PUSH`), the trainer live-update group (`CON-R10`).

## 3. Domain model
- **ChatMessage** `(Id client-minted, TrainerClientId, SenderId, SentAt, Body (opaque),
  Iv, EncryptionVersion, MediaType/Url/ThumbnailUrl never written by the server)`.
- **UserChatKey** `(UserId, DeviceId, PublicKeyJwk, LastSeenAt)` — one ECDH P-256 key per
  device.
- **ChatAttachment** `(TrainerClientId, UploaderId, ObjectKey, DeclaredByteLength,
  CommittedAt, MessageId)`; `Media`: Picture, Video, Audio, Document, VoiceNote.
- Device: `chat_outbox` (plaintext until sent), `ChatKeyStore`, key pins
  `chat_key_pins:<owner>:<partner>`, permanent `AttachmentStore`.
- Read marks: `TrainerClient.TrainerLastReadAt`/`ClientLastReadAt`.

## 4. Requirements

**Encryption and keys**
- CHAT-R1 The server SHALL store an opaque body and SHALL never be given a way to read one.
- CHAT-R2 Each message SHALL be AES-256-GCM under a fresh IV, keyed from ECDH P-256 between the
  sender's device key and each recipient key; an IV SHALL never be reused, so a replay SHALL
  re-encrypt from the outbox plaintext.
- CHAT-R3 `decrypt` SHALL return null rather than throw, so one unreadable message costs one
  bubble; it SHALL retry once per peer per session after refetching keys.
- CHAT-R4 Every device SHALL publish its own key (`PUT api/chat/keys/me`); a second sign-in SHALL
  NOT replace another device's key.
- CHAT-R5 A partner key this account hasn't accepted SHALL receive nothing until the user
  accepts; the check SHALL be in `encrypt` on the same single read of the key list
  (`peerKeysForSending`); a check that can't be made SHALL hold the send. Receiving is never held.
- CHAT-R6 A held send SHALL be pending, not failed, and SHALL NOT count toward
  `maxReplayAttempts`.
- CHAT-R7 The security code SHALL sort its halves so both sides see one code, be derived without
  shifts, and re-read the partner's list when opened; the dialog SHALL tell the user to compare
  before accepting.
- CHAT-R8 Pins SHALL survive sign-out and account switches; the private key SHALL survive
  sign-out (stored under a fixed name with its owner beside it). WHERE web, the private key SHALL
  be a non-extractable `CryptoKey` in IndexedDB.

**Hub and delivery**
- CHAT-R9 Group membership SHALL be tied to an Active relationship. Every conversation SHALL be
  joined again after every connect in one `JoinConversations(ids)` call (≤500 ids, one query),
  which answers with the ids it refused (a refusal is final; a `HubException` means retry the
  batch). `JoinClientGroup` stays for shipped apps.
- CHAT-R10 The transport SHALL keep what the client wants joined; joins SHALL be sent after the
  outbox replay; hub calls stay serial (never raise `MaximumParallelInvocationsPerClient`).
- CHAT-R11 `connected` SHALL be reported at the handshake; chat SHALL wait for no join.
- CHAT-R12 Every join SHALL be followed by a read (`conversationsJoined`: the conversation list
  once, then the history of each conversation with anything newer than the device holds); the
  mark SHALL move only by reads, never a live message.
- CHAT-R13 A send SHALL carry a client-minted id; the server SHALL de-duplicate by it, so
  at-least-once replay behaves as exactly-once.
- CHAT-R14 History SHALL default to 50 and be clamped; the merge (sort by time, dedupe by id)
  SHALL live in one function.
- CHAT-R15 Chat sends SHALL be limited to 60 a minute per user.
- CHAT-R16 Ending a relationship SHALL remove both sides from its chat group
  (`ChatConnections`, this instance), except when the client rejoins the same trainer.

**Attachments**
- CHAT-R17 The server SHALL never write `MediaType`/`Url`/`ThumbnailUrl` on a message (a shipped
  client indexes `MediaType.values` by ordinal).
- CHAT-R18 Each attachment SHALL be encrypted with its own key, carried inside the message's
  encrypted envelope (`ChatBodyCodec`); a replay re-encrypts the envelope, never re-uploads.
- CHAT-R19 Attachment messages SHALL go through `SendMessageV2` (hub methods bind by arity).
- CHAT-R20 Server copies SHALL expire after 45 days (`chat/` prefix lifecycle + reaper); the
  device SHALL keep a permanent copy in `AttachmentStore`.
- CHAT-R21 Uploads and downloads SHALL use presigned URLs minted per request after an
  authorization check.

**Time and push**
- CHAT-R22 A timestamp crossing the API SHALL be an instant (`Z`); a pre-epoch date is missing
  data; only the drawing widget converts to local time.
- CHAT-R23 Chat push SHALL be data-only; the device decrypts and writes the notification
  (`PUSH-R2`).

## 5. Invariants
- CHAT-I1 The first schema stored plaintext and no test noticed (`docs/chat-encryption.md`).
- CHAT-I2 A second sign-in silently took over the first device's identity
  (`docs/chat-multi-device-keys.md`).
- CHAT-I3 A day divider read `01/01/0001` and every time was one offset out
  (`docs/chat-timestamps.md`).
- CHAT-I4 Clearing a browser's site data drops its pins (open remainder,
  `docs/chat-key-continuity.md`).

## 6. Interfaces
Hub `/hubs/chat`: `JoinConversations`, `JoinClientGroup`, `JoinTrainerGroup` (`CON`),
`SendMessage`, `SendMessageV2`, `LeaveClientChat`. REST: `POST api/Chat/hub-ticket`,
`GET api/Chat/{clientId}/history`, `GET api/Chat/conversations`, `POST api/Chat/{otherPartyId}/read`,
`GET/PUT api/chat/keys/me`, `GET api/chat/keys/{otherPartyId}`,
`GET api/chat/attachments/capabilities`, `POST api/chat/{otherPartyId}/attachments`,
`GET api/chat/attachments/{id}/url`, local-disk PUT/GET (HMAC-authorised). App:
`ChatRepository`, `SignalRHubChatClient`, `ChatCrypto`, `ChatKeyStore`, `ChatProvider`,
`CoachChatScreen`, `MessagesScreen`, `ChatSecurityCode`.

## 7. Non-functional
- Browser opens the hub with a 60 s ticket (`AUTH-R11`).
- Unread badges are announced in the nav label (`UI-R19`).

## 8. Acceptance criteria
- Given a lost ack and a replay, the thread holds one message (CHAT-R13).
- Given the partner adds a new device key, the next send is held until the user accepts it
  (CHAT-R5, CHAT-R6).
- Given a 50-day-old photo, the device still opens it from its own store (CHAT-R20).
- Given a message committed while the device was reconnecting, it appears after the join's
  catch-up (CHAT-R12).

## 9. Open questions
- Q-CHAT-1 The AES key is the raw ECDH X coordinate, no HKDF (`docs/chat-encryption.md`);
  `EncryptionVersion` exists for a move to HKDF and AAD-bound message ids. Is that planned?
- Q-CHAT-2 The sender's own other devices aren't pinned (`docs/chat-key-continuity.md`). Accept
  as is, or close it?

## 10. Sources
`docs/chat-architecture.md`, `docs/chat-encryption.md`, `docs/chat-multi-device-keys.md`,
`docs/chat-key-continuity.md`, `docs/chat-attachments.md`, `docs/chat-timestamps.md`,
`docs/sync-architecture.md` part four, `chat-feature-roadmap.md`, `chat-flutter-roadmap.md`.
