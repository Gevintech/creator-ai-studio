# Creator Ai (Flutter)

Create cinematic AI images and videos, and chat with a creative assistant.
Black and amber design taken from the original reference mockup.

## Screens
- Onboarding (3 slides, "Get Started")
- Home feed - greeting, search, notifications, category chips, trending deck, explore feed
- Generate Video - presets, voice waveform, prompt, duration/format, enhance, "Generate AI Video"
- Creator Chat - assistant that writes prompts and sends them to the studios
- Generate Image - styles, aspect ratio, image count, surprise me, results grid
- Library - videos, images, favorites
- Detail viewer, Search, Notifications, Profile and settings

Chats, creations, favorites and settings are saved on the device.
Generation currently uses realistic demo results; a live AI service can be plugged in later.

## Build on GitHub
The workflow at `.github/workflows/build-android.yml` runs on every push to `main`
(or manually from the Actions tab). It:
1. generates the Android project files with `flutter create`
2. applies the app name, id (`com.creatorai.pro`), icon and signing setup
3. runs analysis and tests
4. builds `app-release.apk` and `app-release.aab` and attaches them as downloads

## Play Store signing
Google Play needs the `.aab` signed with your own upload key. Create one once:

```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
base64 -w 0 upload-keystore.jks > keystore.txt
```

Then add these repository secrets (Settings > Secrets and variables > Actions):

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | contents of `keystore.txt` |
| `ANDROID_KEYSTORE_PASSWORD` | keystore password |
| `ANDROID_KEY_ALIAS` | `upload` |
| `ANDROID_KEY_PASSWORD` | key password |

Without these secrets the build still works but is signed with a debug key (fine for testing the APK, not for Play Store upload).

## Run locally
```bash
cd creator_ai
flutter create --org com.creatorai --project-name creator_ai --platforms android .
python3 tool/patch_android.py
flutter pub get
flutter run
```
