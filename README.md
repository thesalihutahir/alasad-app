# Al-Asad Education Foundation app

Android app (Flutter) for listening to the foundation's audio library, online or offline.

- **Same content as the website.** The app reads the public `audios` and `audio_series` collections from the website's Firebase project, so anything published in the website Admin appears here. Drafts, Trash and scheduled items stay hidden, using the same rule as the website (`lib/visibility.js`).
- **Offline listening.** Any audio, or a whole series, can be downloaded into the app's private storage and played with no internet. Downloads continue in the background, can be limited to Wi-Fi, and can be removed to free space.
- **Background playback** with lock-screen and notification controls, speed control, ±15 s skip, and resume from where you stopped.
- Play and download counts are added to the same counters the website uses.

## Configuration

The app needs the website's **public** Firebase web settings at build time (the same values the website sends to every browser as `NEXT_PUBLIC_FIREBASE_PROJECT_ID` and `NEXT_PUBLIC_FIREBASE_API_KEY`). They are not committed. In GitHub: *Settings → Secrets and variables → Actions → New repository secret*:

| Secret | Value |
| --- | --- |
| `FIREBASE_PROJECT_ID` | value of `NEXT_PUBLIC_FIREBASE_PROJECT_ID` in Vercel |
| `FIREBASE_API_KEY` | value of `NEXT_PUBLIC_FIREBASE_API_KEY` in Vercel |

If the API key is restricted to the website's domains in Google Cloud, the app's requests will be refused; allow the Cloud Firestore API for it or create a separate key for the app.

## Build

Every push and pull request runs `flutter analyze`, `flutter test` and builds a release APK (GitHub Actions → the run → *Artifacts*). Pushing a tag such as `v1.0.0` also publishes the APK as a GitHub release.

Local build:

```sh
flutter build apk --release --dart-define=FIREBASE_PROJECT_ID=... --dart-define=FIREBASE_API_KEY=...
```

Test builds are signed with the debug key. Before the first public release, create a release keystore and keep a backup: every future update must be signed with the same key.
