---
title: GitHub Sign-In
description: Sign in using GitHub OAuth Device Flow, review scopes, secure storage, offline verification, and revocation.
---

# GitHub Sign-In

LilygoBox uses **GitHub OAuth App Device Flow** directly from the client — **no backend server and no Client Secret** — solely to display your public avatar and name.

## How to Sign In

1. Open **Settings → Profile → Sign in with GitHub**.
2. Copy the `XXXX-XXXX` one-time code.
3. Click **Open browser** (the app never launches a browser automatically), paste the code at `https://github.com/login/device`, and authorize.
4. Return to LilygoBox to see your avatar (`avatars.githubusercontent.com`), display name, and `@login`.

Closing Profile during authorization does **not** cancel polling (`5 s` interval with `slow_down` backoff).

## Privacy, Storage & Offline Behavior

- **Minimal scope (`scope: ''`)**: Public profile only — no repo, org, email, or write scopes.
- **Secure storage**: Stored via `flutter_secure_storage` under `lilygobox.github.<clientId>.access_token`.
- **Startup verification**: Checks `/user` on launch. HTTP `401` clears the expired token; temporary/offline errors keep the token and show **Re-verify sign-in**.
- **Sign out vs revoke**: Signing out clears the local token only. Revoke remotely at [GitHub Authorized OAuth Apps](https://github.com/settings/applications).

Developers can override the public Client ID at build time with `--dart-define=GITHUB_CLIENT_ID=YOUR_CLIENT_ID`. Never commit a Client Secret.
