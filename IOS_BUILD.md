# GAKI for iOS: build and install without a Mac

Everything is built by GitHub Actions on macOS runners (`macos-26`, Xcode 26.5 pinned in both workflows).
You never open Xcode. The Xcode project is generated from `project.yml` by XcodeGen in CI.

## 0. One-time: put this on GitHub
1. On github.com click **+ → New repository**, name it `gaki-ios`, create it empty.
2. Upload this folder's contents to it (GitHub Desktop, `git push`, or **Add file → Upload files**). `.github/workflows/` must be at the repo root.
3. Open the **Actions** tab. **iOS CI** starts on its own. Green check = project generates, builds and tests pass.


## 0b. Connect login and data (Firebase), required for sign-in
GAKI iOS uses the same Firebase project as the web app, so accounts, profiles and follows are shared. The values are Firebase client config, which is public by design, but we keep them out of the repo anyway.

1. Open console.firebase.google.com, select the GAKI project, then the gear icon, **Project settings**.
2. Under **Your apps** click **Add app**, choose the **iOS** icon, set **Apple bundle ID** to `com.gaki.ios`, click **Register app**. You can skip the remaining wizard steps.
3. **Authentication → Sign-in method**: make sure **Email/Password** and **Google** are enabled (Google is what the web app already uses).
4. Back in **Project settings → Your apps → the iOS app**, click **GoogleService-Info.plist** to download it. Open it in Notepad. You need three values:
   - `API_KEY`
   - `PROJECT_ID`
   - `CLIENT_ID` (ends in `.apps.googleusercontent.com`). If it is missing, you downloaded the plist before enabling Google: enable Google, then download it again.
5. In the GitHub repo: **Settings → Secrets and variables → Actions → New repository secret**. Add:

| Secret | Value |
|---|---|
| `GAKI_FIREBASE_API_KEY` | `API_KEY` from the plist |
| `GAKI_FIREBASE_PROJECT_ID` | `PROJECT_ID` from the plist |
| `GAKI_GOOGLE_CLIENT_ID` | `CLIENT_ID` from the plist |
| `GAKI_HANDOFF_API_URL` | the same URL as `VITE_HANDOFF_API_URL` in your web deployment (optional for now) |

6. Run **iOS Release** again and reinstall. Without these secrets the app builds fine but the login screen says sign-in is not configured.

**Sign in with Apple** needs the paid Apple Developer account. With a free Apple ID the sideload tool removes that capability, so the button is hidden by default. With a paid account: enable **Sign in with Apple** on the App ID in the developer portal, regenerate the provisioning profile, update `PROVISION_PROFILE_BASE64`, add a repo **Variable** `GAKI_APPLE_SIGNIN` = `YES`, and in Firebase enable the **Apple** sign-in provider.

If lists stay empty or you see "You don't have permission", your Firestore security rules do not allow that read for this user. The app uses the same collections as web: `users` and `follows`.

### Check that your secrets reached the app
The four secrets must exist under GitHub > your repo > **Settings > Secrets and variables > Actions > Repository secrets**, with exactly these names: `GAKI_FIREBASE_API_KEY`, `GAKI_FIREBASE_PROJECT_ID`, `GAKI_GOOGLE_CLIENT_ID`, `GAKI_HANDOFF_API_URL`. After each **iOS Release** run, open the run, then the step **Verify config reached the app**. It prints `set (N characters)` or `EMPTY` for each value, never the value itself. Anything `EMPTY` means that secret is missing, misspelled, or the build came from before the workflow passed it in. Secrets are baked in at build time, so changing one always needs a new run.

### Google sign-in: how it works and how to fix it
The "Continue with Google" button is both sign-in and sign-up. It uses your existing Firebase project, so someone who signed up on web lands on the same account and profile. New Google users are asked for a username and display name once; existing users go straight in.

If Google sign-in fails, the login screen shows a plain message. Under it is a small grey line with technical detail and a **Copy details** button. Tap it, then paste the text into the chat with me. It never contains tokens or passwords.

| Message on screen | What to check |
|---|---|
| "Google sign-in isn't set up in this build" | The `GAKI_GOOGLE_CLIENT_ID` secret is empty. Add it (step 5 above), then run **iOS Release** again. |
| "Sign-in isn't configured in this build yet" | `GAKI_FIREBASE_API_KEY` or `GAKI_FIREBASE_PROJECT_ID` is empty. |
| "Google rejected this app's client ID" | The value in `GAKI_GOOGLE_CLIENT_ID` must be the **iOS** `CLIENT_ID` from the `GoogleService-Info.plist` of the iOS app you registered in Firebase (bundle ID `com.gaki.ios`), not the web client ID. Re-download the plist and copy it again. If you use a sideloading tool that changes the bundle ID, tell me, the Firebase iOS app must match it. |
| "An account with this email already exists with a different sign-in method" | Sign in once with the original method (email and password), then try Google again. |
| "Network error" | Check the phone's connection. |
| Nothing happens after closing the Google page | That is a cancel, no message is shown on purpose. |

## 1. Get an unsigned .ipa (free, no Apple Developer account)
1. **Actions → iOS Release → Run workflow → Run workflow** (green button).
2. Wait for the run to finish (about 5 to 10 min), open it, scroll to **Artifacts**, download **GAKI-ipa** (a zip containing `GAKI-unsigned.ipa`).
3. Unzip it on your PC.

### Install on your iPhone from Windows (free Apple ID)
1. Install **iTunes/Apple Devices** from the Microsoft Store (so the PC can see your iPhone), then **Sideloadly** (sideloadly.io) or **AltStore** (altstore.io).
2. Plug in the iPhone, tap **Trust**. On iOS 16+, enable **Settings → Privacy & Security → Developer Mode** and reboot.
3. Sideloadly: drag `GAKI-unsigned.ipa` in, enter your Apple ID, click **Start**. Then on the phone: **Settings → General → VPN & Device Management → your Apple ID → Trust**.
4. **Free Apple ID installs expire after 7 days.** Re-run Sideloadly to refresh. Free accounts also limit you to 3 sideloaded apps.

## 2. Signed build (Apple Developer account, $99/year)
Signed .ipa files install over the air via TestFlight and do not expire after 7 days.

### 2a. Create a certificate without a Mac (Windows/Linux, needs `openssl`; Git Bash includes it)
```bash
openssl genrsa -out gaki.key 2048
openssl req -new -key gaki.key -out gaki.csr -subj "/emailAddress=YOU@EXAMPLE.COM/CN=Your Name/C=IE"
```
1. developer.apple.com → **Certificates, Identifiers & Profiles → Certificates → +** → **Apple Distribution** (use **Apple Development** for dev installs) → upload `gaki.csr` → download `distribution.cer`.
2. Convert to .p12 (pick any password; this is `P12_PASSWORD`):
```bash
openssl x509 -inform DER -in distribution.cer -out distribution.pem
openssl pkcs12 -export -inkey gaki.key -in distribution.pem -out gaki.p12
```
3. **Identifiers → +** → App IDs → App → bundle ID `com.gaki.ios` (explicit). If you change it, change it in `project.yml` and in the workflow's export plist.
4. **Profiles → +** → pick **Ad Hoc** (registered devices; register your iPhone UDID under **Devices** first) or **App Store**. Select the App ID and certificate, download the `.mobileprovision`.

### 2b. Base64 the files
PowerShell:
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("gaki.p12")) | Set-Clipboard
```
(Repeat for the `.mobileprovision`.) Git Bash/Linux: `base64 -w0 gaki.p12`.

### 2c. Add GitHub secrets
Repo → **Settings → Secrets and variables → Actions → New repository secret**:

| Secret | Value |
|---|---|
| `BUILD_CERTIFICATE_BASE64` | base64 of `gaki.p12` |
| `P12_PASSWORD` | password you chose for the .p12 |
| `PROVISION_PROFILE_BASE64` | base64 of the `.mobileprovision` |
| `APPLE_TEAM_ID` | 10-character Team ID (developer.apple.com → Membership details) |
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_BASE64` | optional, TestFlight upload. App Store Connect → Users and Access → Integrations → Keys → generate; base64 of the `.p8` |

Optional repo **Variable** (same page, Variables tab): `EXPORT_METHOD` = `ad-hoc` (default), `app-store-connect`, or `development`. It must match the profile type.

Run **iOS Release** again. With secrets present it signs automatically and uploads `GAKI-signed.ipa`. The temporary keychain, certificate and profile are deleted at the end of the job. Never commit `.key`, `.p12`, `.cer` or `.mobileprovision` files (they are in `.gitignore`).

## Troubleshooting
- **"Pinned Xcode missing"**: the runner image changed. Edit `XCODE_PATH` in both workflows (log lists installed versions).
- **Release run uses unsigned mode unexpectedly**: one of the four required secrets is empty or misspelled.
