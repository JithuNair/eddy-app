# Flutter → Play Store: Clean Deploy Playbook

Distilled from shipping eddy. Follow in order for a new app.

## 1. Signing keystore (once)
```bash
keytool -genkey -v -keystore ~/eddy-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```
- Create `android/key.properties` (NEVER commit):
  ```
  storePassword=...
  keyPassword=...
  keyAlias=upload
  storeFile=C:\\Users\\...\\your-upload.jks
  ```
- `.gitignore` MUST include: `android/key.properties`, `*.jks`, `**/google-services.json`
- In `android/app/build.gradle.kts`: load `key.properties`, wire `signingConfigs.release`, set `buildTypes.release.signingConfig`.
- Record your keystore SHA-1: `keytool -list -v -keystore your.jks -alias upload` → note SHA-1.

## 2. Version (source of truth = pubspec.yaml)
- `version: 0.1.0+1` → versionName `0.1.0`, versionCode `1`.
- **Every upload needs a unique, higher versionCode.** Play rejects duplicates even as drafts. Bump the `+N`.
- `android/local.properties` versionCode gets regenerated from pubspec — don't rely on editing it.

## 3. Build commands
```bash
flutter build appbundle --release   # AAB for Play Store upload
flutter build apk --release          # APK for direct device install/testing
flutter install --release -d <deviceId>
```
- Device id: `flutter devices`. Enable USB debugging + approve the prompt.

## 4. Common build blockers (all hit on eddy)
- **AAB "failed to strip debug symbols"**: install Android SDK `cmdline-tools` (needs `apkanalyzer`). Pin NDK in build.gradle.kts: `ndkVersion = "28.2.13676358"`.
- **JVM target mismatch (Java vs Kotlin)** from plugins: add to `android/gradle.properties`:
  `kotlin.jvm.target.validation.mode=warning`
- **"requires core library desugaring"** (flutter_local_notifications etc.): in app build.gradle.kts →
  `compileOptions { isCoreLibraryDesugaringEnabled = true }` and
  `dependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4") }`
- **JAVA_HOME for raw gradle**: `C:\flutter\jdk17\jdk-17.0.19+10` (flutter doctor -v shows the path).

## 5. Google Sign-In / Drive backup (OAuth) — the big gotcha
- One Android OAuth client in Google Cloud holds **exactly ONE SHA-1**. Adding a second overwrites the first.
- Play **re-signs** your AAB with its own key → different SHA-1 than your upload keystore.
- **Create TWO Android OAuth clients** (Google Cloud → Credentials → OAuth client ID → Android, package name + SHA-1):
  1. Play Store app-signing SHA-1 (from Play Console → Test and release → App signing → "App signing key certificate")
  2. Local upload keystore SHA-1 (for direct installs during dev)
- Put the Drive/scope in the `GoogleSignIn(scopes: [...])` constructor ONLY. A second `requestScopes()` after `signIn()` breaks sign-in silently.
- Propagation after adding a client: ~5 min.

## 6. Play Console policy landmines
- **App category**: some (Health & Fitness, Medical) require an **organization account**. Individual devs → use **Lifestyle / Productivity**. Tags are unrestricted, only the category triggers rejection.
- **App Content → Health declaration**: "Mental and behavioral health" is restricted (org-only). If not a clinical app, declare **"no health features."**
- **Exact alarms** (`USE_EXACT_ALARM`): restricted to alarm-clock/calendar apps. For general apps use only `SCHEDULE_EXACT_ALARM` + in-app permission request, or expect scrutiny.
- **Data safety form**: declare what Firebase Analytics/Crashlytics + Drive collect. "Data encrypted in transit" = yes.
- **Advertising ID declaration**: if Firebase Analytics is present, answer **Yes** → purpose **Analytics** only.
- **Privacy policy URL** required — host free on GitHub Pages.

## 7. Testing track ladder (required for production)
1. **Internal testing** — instant, up to 100 testers by email, no review wait.
2. **Closed testing** — needs **12+ testers opted in for 14 continuous days** before you can apply for production. Send testers the **closed-track opt-in link** (different from internal link).
3. **Apply for production** — form asks: how you recruited, engagement, feedback, what changed, why ready. (Draft answers honestly; ≤300 chars each.)
4. Production review: usually ≤7 days.

## 8. Store listing assets
- App icon: 512×512 PNG.
- Feature graphic: 1024×500 PNG.
- Phone screenshots: 2–8. Tablet (10") screenshots via emulator: `avdmanager create avd --device pixel_tablet ...` then `flutter run`.
- Short description ≤80 chars, full ≤4000.

## 9. Pre-release verification loop
- `flutter analyze` (expect 0 errors; pre-existing warnings OK).
- Cold-launch test on device — a throw in `main()` before `runApp` hangs on the splash logo. **Wrap every init (`await X.init()`) in try/catch** so no single service blocks startup.
- Debug device crashes: `adb logcat -c` then relaunch, filter `E flutter|Unhandled Exception|FATAL`. adb at `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`.

## 10. Library gotchas learned
- **just_audio**: `player.play()` resolves only when playback FINISHES — do NOT `await` it or fades/next-line code never runs (silent audio). Use `LoopMode.one` for gapless loops.
- **just_audio_background** (`0.0.1-beta.x`): beta, hung all playback on eddy — avoid; use mature `audio_service` if you need background playback.
- **Audio loops**: MP3 has encoder padding → never gapless. Convert ambient loops to **OGG Vorbis**. Synthesized filtered-noise (rain/wind) loops perfectly (stationary signal).
