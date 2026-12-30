# Push notifications: what the backend needs to build

The app (from version 1.0.32) is ready. It already:

- registers each phone's push token with `POST /v1/me/devices` after sign-in (it gets 404 today and simply tries again on the next launch), and again whenever the token changes;
- calls `DELETE /v1/me/devices/{device_id}` on sign-out;
- shows pushes as a banner while the app is open, and refreshes the job or money screen when a push is tapped.

So once the two endpoints below exist and the server sends pushes, it works with no new app release.

Firebase project id: `djobs-fad2b`.

---

## 1. `POST /v1/me/devices` (signed-in user)

Body sent by the app:

```json
{
  "token": "<FCM registration token>",
  "platform": "android",
  "app_version": "1.0.32",
  "device_id": "<the same device_id the app sends at sign-in>"
}
```

- `platform` is `android` or `ios`.
- Upsert by `device_id`: one row per phone. If the token or the user changed, update the row.
- Store: `user_id`, `device_id`, `platform`, `token`, `app_version`, `last_seen_at`.
- Answer `200` or `201` with `{ "data": { ... } }`. Any body is fine; the app does not read it.

## 2. `DELETE /v1/me/devices/{device_id}` (signed-in user)

- Delete that row. Answer `200` or `204`; `404` is fine too.

Please add both to `openapi.yaml` (operationIds `registerDevice` and `removeDevice`).

---

## 3. Sending a push

Use FCM HTTP v1:

`POST https://fcm.googleapis.com/v1/projects/djobs-fad2b/messages:send`

with an OAuth2 token from a Firebase service account (scope `https://www.googleapis.com/auth/firebase.messaging`). In Laravel, `kreait/laravel-firebase` does this. The owner will give you the service-account key privately: keep it in the server's secrets, never in git or logs.

Send to every token of the user (a user may have more than one phone). Remove a token when FCM answers `UNREGISTERED` or `INVALID_ARGUMENT`.

### The message format the app understands

```json
{
  "message": {
    "token": "<device token>",
    "notification": {
      "title": "Kofi accepted your job",
      "body": "He is on his way to East Legon."
    },
    "data": {
      "type": "job",
      "job_id": "<job uuid>"
    },
    "android": {
      "priority": "high",
      "notification": { "channel_id": "djobs" }
    },
    "apns": { "payload": { "aps": { "sound": "default" } } }
  }
}
```

- `notification.title` / `body`: short, plain words. Optional `notification.image` (an https picture) shows as a large picture on Android.
- `data.type`: `job`, `estimate`, `payment`, `payout`, `case`, `chat`. All `data` values must be strings.
- `data.job_id`: the job it is about (when there is one). The app uses it to refresh that job.
- `android.notification.channel_id` = `djobs` (the app's high-importance channel, so it pops down at the top).

### Suggested moments to send (start with what is easy)

| To | When | Example title |
|---|---|---|
| Customer | first estimate received | "You have an estimate" |
| Artisan | booked (estimate accepted) | "You got the job" |
| Customer | artisan on the way / arrived | "Kofi is on the way" |
| Customer | job marked complete | "Job done: please confirm" |
| Artisan | customer confirmed, money released | "You've been paid ₵250" |
| Artisan | payout sent to MoMo | "₵250 sent to your MoMo" |
| Both | new chat message | "New message from Kofi" |
| Both | reply on a case | "D-JOBS replied to your case" |

The real-time events you already send stay as they are; the push is for when the app is closed.

---

## 4. Optional: update push to old versions only

The update push to everyone already works from the Firebase console (topic `app-update`). If you want to send it only to old versions: pick rows whose `app_version` is below the latest and send

```json
{ "notification": { "title": "D-JOBS has an update", "body": "Update now to get the newest features." },
  "data": { "type": "app_update", "store_url": "https://play.google.com/store/apps/details?id=com.wgghana.djobs" } }
```

(use `https://apps.apple.com/app/id6849558369` for iOS tokens).
