# Avatars — spec

Prefix `AVATAR` · Status: as-built 2026-11-22 · Code: API `Controllers/AvatarController.cs`, `Services/AvatarService.cs`, `User.AvatarId`; app `lib/core/avatars/`, `lib/core/widgets/client_avatar.dart`, `lib/feature/auth/presentation/widgets/profile_picture_editor.dart`

## 1. Purpose
A user sets a profile picture that appears on every avatar of them in the console and in chat.

## 2. Scope
In: set, remove, list, draw, cache. Out: progress photos (`PHOTO`).

## 3. Domain model
- `User.AvatarId?`; one object at `avatar/{userId:N}/{avatarId:N}`.
- Not a synced root, not a field on any roster or chat DTO.

## 4. Requirements
- AVATAR-R1 `GET api/Avatar` SHALL list the caller and the other side of each Active
  relationship, in one query; that list SHALL be the whole access rule.
- AVATAR-R2 A new picture SHALL get a new id, so a key never changes what it holds; the device
  SHALL cache bytes by avatar id, never by signed URL.
- AVATAR-R3 Setting SHALL check the object's real length before the column points at it, then
  delete everything else under the prefix.
- AVATAR-R4 Account deletion SHALL delete the prefix before the user, never blocking on the store.
- AVATAR-R5 Sign-out SHALL clear the pictures and their files.
- AVATAR-R6 `ClientAvatar` SHALL be the only widget that draws a person; it SHALL look the
  picture up by the id it already has and fall back to initials (no provider, no picture, not
  loaded yet, failed), with no loading or error state.
- AVATAR-R7 The provider SHALL read its list on the first avatar drawn (a restored session can
  open on any route).
- AVATAR-R8 `ProfileImageUrl` SHALL be accepted from clients and never rendered.
- AVATAR-R9 Avatars SHALL be free.

## 5. Invariants
- AVATAR-I1 A load in one screen's `initState` was skipped by the others; only a browser found it
  (`docs/profile-pictures.md`).

## 6. Interfaces
`GET api/Avatar`, `POST api/Avatar/upload` (mint), `PUT api/Avatar`, `DELETE api/Avatar`;
`AvatarProvider`, `ClientAvatar`, `ProfilePictureEditor`.

## 7. Non-functional
Presigned URLs, 15 minutes.

## 8. Acceptance criteria
- Given a relationship ends, the former partner's next avatar list no longer contains the user
  (AVATAR-R1).
- Given a failed download, initials are shown with no error UI (AVATAR-R6).

## 9. Open questions
None.

## 10. Sources
`docs/profile-pictures.md`.
