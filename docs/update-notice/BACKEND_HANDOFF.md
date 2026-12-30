# D-JOBS "update available" notice: what the backend needs

For the backend developer (API at `https://api.domesticjobs.org/v1`). The app side is described in `README_FOR_CLAUDE_ON_WINDOWS.md`. The mobile app will use Firebase for the update prompt and for push. **The first version needs nothing from the backend**, because the owner can send an update push from the Firebase console to the topic `app-update`. The items below make it better and let your system send pushes itself.

## Needed now: nothing blocking

The in-app prompt reads Firebase Remote Config directly. The topic push can be sent from the Firebase console.

## Recommended: store the device push token (small endpoint)

The app has a note that "push-token registration is left out until the app has an FCM integration", so this endpoint does not exist yet. Please add:

`POST /v1/me/devices` (signed-in user)

```json
{
  "token": "<FCM registration token>",
  "platform": "ios",
  "app_version": "1.0.31",
  "device_id": "<same device_id the app already sends at sign-in>"
}
```

- Upsert by `device_id` (or by token) so a phone has one row. Replace the token when it changes. The app sends it after sign-in and whenever Firebase refreshes the token.
- `DELETE /v1/me/devices/{device_id}` on sign-out or account closure.
- Store `user_id`, `platform`, `token`, `app_version`, `last_seen_at`.
- Please also add it to the API spec (OpenAPI) so the app's method is named after its `operationId`, as the other endpoints are.

This lets you do things the topic cannot: send to users on an old version only (`app_version` below the latest), and send other pushes later (job updates, payments).

## Recommended: sending the update push yourself (FCM HTTP v1)

1. Firebase console > Project settings > Service accounts > **Generate new private key**. This JSON is a secret: keep it in the server's environment or secret store, never in git, never in a chat.
2. Send with the FCM HTTP v1 API: `POST https://fcm.googleapis.com/v1/projects/<PROJECT_ID>/messages:send` with an OAuth2 token made from that service account (scope `https://www.googleapis.com/auth/firebase.messaging`). In Laravel the `kreait/laravel-firebase` package does this.
3. Message to everyone: topic `app-update`.
   Message to old versions only: send per token (batches of up to 500) to the rows whose `app_version` is below the latest.
4. Payload:

```json
{
  "message": {
    "topic": "app-update",
    "notification": {
      "title": "D-JOBS has an update",
      "body": "Update now to get the newest features."
    },
    "data": {
      "type": "app_update",
      "store_url": "https://apps.apple.com/app/id6849558369"
    },
    "apns": { "payload": { "aps": { "sound": "default" } } }
  }
}
```

   Use the Play Store URL in `store_url` for Android tokens.
5. Remove tokens that FCM answers with `UNREGISTERED` or `INVALID_ARGUMENT`.

## Optional: a version endpoint as a fallback

If you would rather not depend on Remote Config, `GET /v1/app-version?platform=ios` (no sign-in) could return:

```json
{
  "latest": "1.0.31",
  "min_supported": "1.0.27",
  "title": "Update available",
  "message": "New: choose your partner manager, ask for help.",
  "store_url": "https://apps.apple.com/app/id6849558369"
}
```

Not required for the first version; tell the owner if you add it and the app can use it as a second source.

## Things to ask the owner for

- The Firebase **project id** (not secret).
- The service-account JSON, through a safe channel, only if you will send pushes yourself.

## Please do not

- Put the service-account key, the APNs `.p8` key, or any token in the repository, in the app, or in logs.
- Send marketing pushes to everyone without the user having allowed notifications; FCM already skips phones that turned push off, but do not treat a missing permission as consent for other kinds of messages.
