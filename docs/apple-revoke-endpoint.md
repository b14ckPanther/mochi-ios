# Sign in with Apple token revocation

Apple expects an app that offers Sign in with Apple to revoke the user's tokens when they delete their account. Revoking needs a client secret signed with a private `.p8` key, so it runs on Mochi's web server (OA-Tutor, PR #48), never in the app.

## Endpoint

`POST https://mochi.darb.co.il/api/apple/revoke`

The URL is the one constant `Account.revokeURL` in `Mochi/Data/Account.swift`.

### Request

```json
{ "authorizationCode": "<UTF-8 string of ASAuthorizationAppleIDCredential.authorizationCode>" }
```

The code must be fresh, because codes expire after about five minutes. The app does not store the code from sign-in. When the user taps **Delete account**, the sheet asks them to confirm with Apple (`SignInWithAppleButton(.continue)`), which returns a new code. See `DeleteAccountSheet` in `Mochi/UI/SettingsView.swift`.

### Responses

| Status | Body | App behaviour |
|---|---|---|
| 200 | `{"ok": true}` | "Your account and progress are deleted." |
| 400 | `{"error": "..."}` (bad or expired code) | deletes locally, then explains how to stop using Sign in with Apple in Settings |
| 502 | `{"error": "..."}` (Apple refused or timed out) | same |
| 503 | `{"error": "..."}` (server keys not set yet) | same |
| no network | none | same |

Deletion is never blocked. The app erases everything first, whatever the server says.

### Server side

1. Exchange the code: `POST https://appleid.apple.com/auth/token` with `client_id`, `client_secret`, `code` and `grant_type=authorization_code`. This returns a `refresh_token`.
2. Revoke it: `POST https://appleid.apple.com/auth/revoke` with `client_id`, `client_secret`, `token=<refresh_token>` and `token_type_hint=refresh_token`.
3. The `client_secret` is an ES256 JWT signed with the `.p8` key:
   - header: `kid = APPLE_KEY_ID`;
   - claims: `iss = APPLE_TEAM_ID`, `iat`, `exp` (at most 6 months), `aud = https://appleid.apple.com`, `sub = APPLE_CLIENT_ID`.
4. Store nothing.

### Environment variables (Vercel)

| Name | Value |
|---|---|
| `APPLE_TEAM_ID` | `KHQ29Z6A7S` |
| `APPLE_CLIENT_ID` | `dev.zangeel.mochi` (the app's bundle id) |
| `APPLE_KEY_ID` | ID of a Sign in with Apple key (Certificates, Identifiers & Profiles › Keys) |
| `APPLE_PRIVATE_KEY` | contents of that `.p8` file |

Until these are set the endpoint answers 503, and the app handles that calmly.
