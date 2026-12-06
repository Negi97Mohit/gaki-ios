# GAKI for iOS: build and install without a Mac

Everything is built by GitHub Actions on macOS runners (`macos-26`, Xcode 26.5 pinned in both workflows).
You never open Xcode. The Xcode project is generated from `project.yml` by XcodeGen in CI.

## 0. One-time: put this on GitHub
1. On github.com click **+ → New repository**, name it `gaki-ios`, create it empty.
2. Upload this folder's contents to it (GitHub Desktop, `git push`, or **Add file → Upload files**). `.github/workflows/` must be at the repo root.
3. Open the **Actions** tab. **iOS CI** starts on its own. Green check = project generates, builds and tests pass.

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
