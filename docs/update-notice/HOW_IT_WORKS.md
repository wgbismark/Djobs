# How the "please update" notice works, in plain words

## Do we need the backend? No, not for the first version.

Everything for version 1 runs on Firebase, which the owner controls from the Firebase console. The backend developer is only needed for the optional extras in the last section.

| Part | Who does it | Backend needed? |
|---|---|---|
| Popup inside the app ("A new version is available") | App reads Firebase Remote Config | No |
| Forced update for very old versions | Same, via `*_min_supported_version` | No |
| Push to everyone ("D-JOBS has an update") | Owner sends it from the Firebase console to topic `app-update` | No |
| Push only to people on an old version | Backend stores tokens, sends through FCM | Yes (optional) |
| Other pushes later (job updates, payments) | Backend sends through FCM | Yes (later) |

## The flow, step by step

### A. One-time setup (owner, in the consoles)
1. Create the Firebase project, add the iOS and Android apps (`com.wgghana.djobs`), download the two config files, give them to the Windows Claude.
2. Make the Apple push key (.p8), upload it to Firebase, turn on Push Notifications for the app id in Apple Developer.
3. Create the Remote Config keys listed in `README_FOR_CLAUDE_ON_WINDOWS.md` and publish.

### B. Build and ship the feature (Windows Claude, then Codemagic)
1. Windows Claude follows `README_FOR_CLAUDE_ON_WINDOWS.md` on this branch, tests on a real iPhone, and asks the owner before pushing.
2. Merge to `main`, run Codemagic "iOS Release", submit the new version to Apple as usual. Before submitting, update the App Privacy label (Device ID) if Apple asks for it.
3. Users must install this version once. From then on, they get update notices.

### C. Every future release (owner, about 2 minutes, no code)
1. The new version is approved and live on the App Store.
2. In Firebase > Remote Config, set `ios_latest_version` to the new number (and `update_message` if wanted), then Publish.
3. Users who open the app now see the popup, once a day, with **Update** and **Later**.
4. To also push it to people who have not opened the app: Firebase > Messaging > New campaign > Notification > target the topic `app-update` > send.
5. To force old versions to update (for example after a security fix or a breaking API change): raise `ios_min_supported_version`. The popup then has only **Update**.

Do step 2 only after Apple has approved and released the version, otherwise people tap Update and find nothing new.

### D. What the user sees
- Opens the app, sees "Update available" with a short line on what is new, taps **Update**, the App Store opens on D-JOBS.
- Or gets a push on the lock screen, taps it, the App Store opens.
- If their version is below the minimum, there is no Later button until they update.

## The optional backend extras (later, only if wanted)
See `BACKEND_HANDOFF.md`:
1. `POST /v1/me/devices` to store each phone's push token and app version.
2. Sending through FCM from the server, so pushes can go only to old versions or to one person.

Neither blocks the first release.

## What can go wrong
- **Old installs (1.0.30 and earlier) never see this.** They have no Firebase. This is unavoidable.
- A user who refused notifications gets no push, but still gets the in-app popup.
- If Firebase cannot be reached, the app shows no popup and works normally (defaults mean "no prompt").
- A wrong store link makes the Update button useless: test both URLs once.
- Android: this works the same way once the Play Store version exists; until then leave the `android_*` values at `0.0.0`.
