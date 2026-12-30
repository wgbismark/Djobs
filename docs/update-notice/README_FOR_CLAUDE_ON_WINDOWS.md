# Task: "A new version is available" notice, using Firebase

This file is the brief for the Claude Code session on the Windows PC. Read it fully, then do the work on this branch (`feature/update-notice`). The owner's wishes: tell users their app is out of date so they update, using Firebase. Keep replies to the owner short and simple.

Also read `HOW_IT_WORKS.md` (the flow in plain words, and why no backend is needed for version 1) and `BACKEND_HANDOFF.md` (optional extras for the backend developer).

## What we are building (two layers)

1. **In-app update prompt (Firebase Remote Config).** On launch and on resume, the app compares its own version with two Remote Config values and shows a dialog.
   - Soft prompt: "A new version of D-JOBS is available" with **Update** and **Later**. Shown at most once per day per version.
   - Forced prompt: if the app version is below `min_supported_version`, the dialog has only **Update** and cannot be dismissed.
   - **Update** opens the App Store page (iOS) or Play Store page (Android) with `url_launcher` (already a dependency).
   - The owner edits the values in the Firebase console, no app release and no backend work needed.
2. **Push notification (Firebase Cloud Messaging).** Users who have not opened the app get a push such as "D-JOBS has an update. Tap to get the new features." Tapping it opens the store page. Sent from the Firebase console (Messaging > new campaign > topic `app-update`) or by the backend (see `BACKEND_HANDOFF.md`).

Layer 1 is the one that matters most: it works even if the user turned push off. Layer 2 is the nudge.

### Remote Config keys (create these in the Firebase console)

| Key | Example | Meaning |
|---|---|---|
| `ios_latest_version` | `1.0.31` | newest version on the App Store |
| `ios_min_supported_version` | `1.0.27` | below this, the prompt is forced |
| `android_latest_version` | `1.0.31` | newest on Google Play |
| `android_min_supported_version` | `1.0.27` | below this, forced |
| `update_title` | `Update available` | dialog title |
| `update_message` | `New: choose your partner manager, ask for help...` | dialog body (plain text, short) |
| `ios_store_url` | `https://apps.apple.com/app/id6849558369` | opens on Update |
| `android_store_url` | `https://play.google.com/store/apps/details?id=com.wgghana.djobs` | opens on Update |

Defaults in code must be "no prompt" (latest = `0.0.0`, min = `0.0.0`), so a failed fetch never blocks anyone.

## IMPORTANT facts and limits

- **Old builds cannot get this.** 1.0.30 and earlier have no Firebase in them. Only users who install the first release that contains this feature will ever see the prompt or the push. So ship this feature early and do not rely on it for the update that contains it. Tell the owner this plainly.
- iOS push needs paid-Apple-account setup (below). Remote Config does not need push or any permission.
- Use `package_info_plus` for the installed version (not the pubspec `+NN`: Codemagic overrides the build number with `--build-number=$BUILD_NUMBER`). Compare only the `major.minor.patch` part, numerically (so `1.0.9` < `1.0.31`).
- Store builds use `--dart-define=STORE=true`. The demo flavour (`applicationIdSuffix = ".demo"`) must not crash if Firebase is missing for it: either register the `.demo` id in Firebase too, or skip Firebase init when the demo flag is set.
- The Flutter on the old Linux machine was too old (Dart ^3.14 needed). Use the Windows PC's current Flutter and run `flutter analyze` and `flutter test` before committing.
- Do **not** type or commit any secret. `google-services.json` and `GoogleService-Info.plist` are app config, not secrets, and are normally committed, but the FCM **service-account key** and the **APNs key (.p8)** are secrets: never commit them (see below).
- Never `git push` or merge without asking the owner first. Commits in the owner's name only, no Claude co-author line.

## What the owner must do in the consoles (ask for it; do not guess files)

1. **Firebase project.** Create (or reuse) one Firebase project. Add an iOS app with bundle id `com.wgghana.djobs` and an Android app with `com.wgghana.djobs`. Download `GoogleService-Info.plist` and `google-services.json` and give them to you.
2. **APNs key for iOS push.** Apple Developer > Certificates, Identifiers & Profiles > Keys > new key with **Apple Push Notifications service (APNs)**. Download the `.p8` once, note the Key ID and Team ID. Upload the `.p8` in Firebase > Project settings > Cloud Messaging > Apple app configuration. Keep the `.p8` off git.
3. **App ID capability.** In Apple Developer > Identifiers > `com.wgghana.djobs`, switch on **Push Notifications**. After that the App Store provisioning profile must be regenerated. Codemagic's `xcode-project use-profiles` uses the profile fetched by the `app_store_connect: codemagic` integration; make sure the profile it uses was created after the capability was enabled (delete the old profile in Apple Developer if the build says the profile has no `aps-environment`).
4. **Remote Config.** Create the keys in the table above and publish.
5. Send you the Firebase project id and confirm all of the above is done.

## Code to write

Add to `pubspec.yaml`: `firebase_core`, `firebase_messaging`, `firebase_remote_config`, `package_info_plus`. Use versions that resolve with Dart ^3.14.

1. `lib/main.dart`: `await Firebase.initializeApp()` before `runApp`, wrapped in try/catch so the app still starts without Firebase (log only).
2. New `lib/core/update/update_service.dart` (plain class, easy to test):
   - `fetch()` sets `RemoteConfig` defaults, `minimumFetchInterval` 1 hour (use 0 in debug), `fetchAndActivate()`.
   - `UpdateDecision decide({installed, latest, min})` returns `none`, `soft` or `forced`. Pure function: unit-test it in `test/update_decision_test.dart` (equal, newer, older, `1.0.9` vs `1.0.31`, garbage strings = `none`).
   - Remembers the last version the user said "Later" to and the day, in the existing secure storage or `shared_preferences` (add it if needed), so the soft prompt shows once a day.
3. New `lib/core/update/update_gate.dart`: a widget placed in `lib/app.dart` around the whole app (above the role switch, so it appears on the chooser, customer, artisan and shop sides). It checks after the splash lifts and on `AppLifecycleState.resumed`. Show the dialog with the app's own theme tokens (see `lib/core/theme`), dark mode aware. Forced = `PopScope(canPop: false)` and no Later button.
4. New `lib/core/update/push.dart`:
   - Ask notification permission **only when it makes sense** (not on first launch before sign-in; after sign-in is fine), `FirebaseMessaging.instance.subscribeToTopic('app-update')`.
   - Get the FCM token and send it to the backend once the endpoint exists (see `BACKEND_HANDOFF.md`). Until then, topic subscription alone is enough for the console-sent update push. Remove the note at the top of `lib/core/api/djobs_api.dart` ("Push-token registration is left out...") when the endpoint is added.
   - Handle a tap on a push whose `data.type == "app_update"`: open the store URL from `data.store_url` (fall back to the Remote Config URL).
   - Show the push when the app is in the foreground only as a small in-app banner or ignore it (the Remote Config prompt already covers it). Do not show two prompts.
5. Android: apply the Google services Gradle plugin (`com.google.gms.google-services`) in `android/settings.gradle.kts` and `android/app/build.gradle.kts`, put `google-services.json` in `android/app/`, add `POST_NOTIFICATIONS` to the manifest. This project uses AGP 9.3.1 and Kotlin 2.4.20, so check plugin compatibility.
6. iOS: add `ios/Runner/Runner.entitlements` with `aps-environment` = `production`, link it in the Xcode project (Runner target, Release and Profile; `development` for Debug), add `UIBackgroundModes` > `remote-notification` to `Info.plist`, put `GoogleService-Info.plist` in `ios/Runner/` and add it to the target's resources. Keep the CocoaPods/SPM setup that already builds on Codemagic (note the "Allow Swift package plugins" step in `codemagic.yaml`).
7. Tests: the decision function, and a widget test that the forced dialog has no Later button.
8. Do not change `codemagic.yaml` unless the build needs it; if it does, say what and why. `submit_to_testflight` must stay `false`.

## Apple review and privacy (do not skip)

- Adding FCM adds a push token / device identifier. In App Store Connect > App Privacy, check whether **Device ID** (used for App Functionality, not linked to tracking) needs adding to the published label, and update it **before** submitting the build. Never turn on tracking.
- The reviewer account notes carry over. Add a line to the review notes: "The app asks for notification permission after sign-in; push is used only to tell users when a new version is available."
- Push permission text is shown by iOS itself; no new `Info.plist` string is needed for notifications.

## Definition of done

- `flutter analyze` clean, `flutter test` passes (the old demo-shop walk-through test failed before this work; mention it, do not fix it here).
- A debug build on a real iPhone shows: soft prompt, forced prompt (set `ios_min_supported_version` above the installed version), and a push from the Firebase console on the topic `app-update` that opens the store when tapped.
- Report to the owner in plain words: what works, what still needs a console step, and that old installs will not see it.
- Do not push. Ask the owner first.
