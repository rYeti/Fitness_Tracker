# The profile endpoint: a session that outlived its own revocation

`PUT api/Auth/profile` saves a user's name, email and date of birth. It looked like the
most harmless endpoint in `AuthController`. A security audit found that it was in fact
two back doors, both opened by nothing more than an access token:

1. **It minted a session.** Its answer was a fresh access token *and a fresh 30-day
   refresh token*, issued to whoever presented any valid access token. A password reset,
   a password change and the refresh endpoint's reuse detection all end a session by
   revoking its refresh tokens; none of them can touch an access token already issued,
   which stays valid for its 60 minutes. Inside those 60 minutes, one call to this
   endpoint turned the surviving access token into a brand-new refresh token, and the
   reset had achieved nothing. The intruder it was meant to throw out was back in for
   another month, and could do it again before that ran out.
2. **It moved the recovery address.** The email is where `forgot-password` sends its
   link. The endpoint changed it with no password, so the same access token could set
   the email to an address the intruder owns, ask for a reset, and own the account for
   good: the real owner's password no longer works and the reset links go elsewhere.

This document explains what changed, why nothing in the build noticed, and the rule it
leaves behind. Line references are to the commit that introduces it.

---

## 1. Why the compiler and the tests were silent

Nothing here was *wrong* in any way a machine checks. `UpdateProfileAsync` ended with
`return await IssueTokensAsync(user);`, which is exactly what `LoginAsync` and
`RegisterAsync` end with, and it type-checks the same way. The tests that pin the session
rules (`ConsentAndSecurityTests`) each check one door: *a reset makes the old refresh
token useless*, *a password change signs out other devices*. Each passes. None of them
asks the question that matters: **after the session is revoked, is there any endpoint
that can make a new one?** That is a property of the whole API, and it fails at whichever
endpoint you forgot, not at the one under test.

The same shape applies to the email. "Change the email" and "send a reset link to the
email" are two features written at different times, each correct on its own. Only
together do they make "hold an access token for a minute" equal to "own the account".

| Defect | Compiler | Tests |
| --- | --- | --- |
| Profile save mints a refresh token | Any `AuthResponseDto` type-checks | Revocation tests used the refresh endpoint, never the profile one |
| Email changes without a password | `string` is `string` | Reset tests registered with the right email and never changed it |

## 2. What it does now

### 2.1 An access token names its session (`sid`)

`IssueTokensInternalAsync` now picks the refresh token's id *before* it signs the access
token, and puts it in the token as the standard `sid` claim
(`AuthService.GenerateJwtToken`). So every access token says which refresh token was
minted beside it. `ClaimsPrincipal.TryGetSessionId` reads it back, next to
`TryGetUserId` in the one file allowed to read claims
(`Services/ClaimsPrincipalExtensions.cs`). The JWT middleware renames `sid` to
`ClaimTypes.Sid` on the way in, so the reader accepts both. The test
`The_session_claim_survives_the_jwt_middleware` runs a real bearer pipeline, because
only that shows which name a controller actually sees.

### 2.2 The profile save rotates a live session, or refuses

`UpdateProfileAsync` now takes the session id and, before changing anything, looks up
that refresh token. It must belong to the caller, be unrevoked and be unexpired. If not,
the answer is `SessionEnded`, and the controller returns `Challenge()`: a 401 with
`WWW-Authenticate: Bearer`. That is the header the app already reads as "this session is
over" (`docs/auth-session-expiry.md` §4.2). Nothing is saved and nothing is minted.

If the session is live, the profile is saved and the session is **rotated** exactly like
`RefreshAsync` does it: a new pair is issued, the old refresh token is revoked and
`ReplacedByTokenId` points at the new one. The answer has the same shape as before
(`AuthResponseDto` with `token` and `refreshToken`), so a shipped build stores the new
pair the way it always did.

Why rotate rather than just check? Think of a thief who copied an access token while the
owner's session is still alive. The check alone would let them mint a sibling refresh
token that survives the owner's logout. With rotation, the thief's call revokes the
refresh token the owner's phone still holds. The next time the phone refreshes, it
presents that revoked token, reuse detection fires, and every token in the account dies,
including the thief's. The owner is signed out, which is the right signal.

### 2.3 Changing the email takes the current password

`UpdateProfileRequestDto` gained an optional `CurrentPassword`. When the email differs
from the stored one (an ordinal comparison, so even a change of letter case counts), the
password must be present and correct, or the answer is 400
`{error: "current_password_required"}` and nothing is saved. When the email is unchanged
the password is not needed. That is what every shipped build sends, because its settings
screen sends the stored email back unless the user edits it.

The app (`user_settings_screen.dart`) now asks for the current password in a dialog,
but only when the email field actually changed. It sends the password with the save and
shows `authFailureCurrentPasswordIncorrect` when the API refuses. The screen used to show
nothing on any failed save. It now shows a snackbar with the failure's message.

## 3. What it costs shipped builds

| Build | Edits name / birthday | Edits email |
| --- | --- | --- |
| New | Works, stores rotated pair | Asks for password, works |
| Shipped | Works, stores rotated pair (unchanged code path) | Refused with 400, silently (that screen never showed errors) |
| Any, with an access token minted before this deploy | 401 for at most one access-token lifetime (60 min), because the token has no `sid` | same |

The last row is deliberate. A token without `sid` cannot be tied to a live session, and
treating it as live would leave the hole open for exactly the tokens an intruder holds
today. The cost is one failed profile save in the first hour after the deploy. The second
row is the point of the fix: an old build can no longer change the email, because it
cannot prove it knows the password.

## 4. Alternatives rejected

**Stop returning tokens from the profile endpoint.** This was the audit's first
suggestion, and it is the cleanest API. But shipped builds write whatever comes back into
secure storage (`auth_provider.dart`, `updateProfile`). An answer without a
`refreshToken` makes `AuthResponseModel.fromJson` store `''`, and
`TokenRefreshService._doRefresh` reads an empty refresh token as "session ended". So every
shipped user who edited their name would be signed out an hour later. Keeping the shape
and binding it to a live session closes the hole without that cost.

**Mint only if the user has *some* live refresh token.** This is defeated by the very case
it is meant for: after a reset, the owner signs in again, and now a live token exists.
The check has to be about *this* token's session, which is why the claim exists.

**A per-user token generation claim** (bump a counter on reset or password change, and
refuse any access token with an older one) would also end the *access* token at once, on
every endpoint. It is the stronger fix for "an access token outlives a reset" in general.
But it touches every request's validation, so it was left out of this change on purpose.
`sid` closes the part where a surviving access token makes itself permanent. The
remaining risk is a 60-minute window of ordinary API access, the same as for any bearer
token.

**Hold a changed email as pending until the new address confirms a link.** This is better
again, because it also covers an intruder who knows the password. But it needs a new
table, a new email template and a confirmation endpoint. That is product work for the
owner to decide (see §6). A notice to the old address was left out for the same reason.

## 5. The rule this leaves behind

> **A session is made in exactly three places: sign-in, registration, and a refresh of a
> live session.** Any other endpoint that answers with a refresh token must prove the
> session behind its access token is still live (`TryGetSessionId` plus an unrevoked,
> unexpired row) and rotate it. Never mint from the access token alone.
>
> **What decides who can recover the account (today, the email) changes only with the
> current password.** Such a field is not profile data.

The general lesson: revoking a credential only works if nothing that is still valid can
mint a new one. When you add a revocation, list every endpoint that issues the thing you
just revoked, and ask what each one needs to see first.

## 6. Left for the owner

- Whether to confirm a new email address by link before it takes effect, and whether to
  notify the old address of the change. Both are defense in depth for an intruder who
  knows the password.
- The per-user generation claim (§4), if a reset should end access tokens immediately
  rather than within the hour.
