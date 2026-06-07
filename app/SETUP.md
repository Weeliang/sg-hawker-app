# SG Hawker App — Setup Guide

## 1. Install Flutter SDK

### Option A: Winget (if available)
```powershell
winget install --id Google.Flutter
```

### Option B: Chocolatey
```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
iex ((New-Object System.Net.WebClient).DownloadString('https://chocolatey.org/install.ps1'))
choco install flutter
```

### Option C: Manual (most reliable)
1. Download from: https://docs.flutter.dev/get-started/install/windows/mobile
2. Extract to `C:\dev\flutter`
3. Add `C:\dev\flutter\bin` to your PATH environment variable
4. Open a new PowerShell and run: `flutter doctor`

## 2. Verify installation
```powershell
flutter doctor
```
All checkmarks except Chrome/Web are fine — we only need Android.

## 3. Install Android Studio (for emulator)
Download from: https://developer.android.com/studio
- During setup, install "Android Virtual Device" (AVD)
- Create a Pixel 6 emulator running API 34+

## 4. Configure the API URL

Edit `lib/config.dart`:
- **Android emulator**: `http://10.0.2.2:8000/api/v1` (already set — 10.0.2.2 maps to your PC's localhost)
- **Physical device on same WiFi**: `http://192.168.x.x:8000/api/v1` (your PC's LAN IP)
- **Deployed on Railway**: `https://your-app.railway.app/api/v1`

## 5. Start the API server
```powershell
cd C:\Users\weeli\OneDrive\Desktop\sg-hawker-api
uvicorn main:app --host 0.0.0.0 --port 8000 --reload
```

## 6. Run the app
```powershell
cd C:\Users\weeli\OneDrive\Desktop\sg_hawker_app
flutter pub get
flutter run
```

Select your emulator or connected device when prompted.

## 7. Build release APK
```powershell
flutter build apk --release
```
APK will be at: `build\app\outputs\flutter-apk\app-release.apk`

---

## App screens

| Screen | Description |
|--------|-------------|
| Nearby | GPS-based hawker centre list, sorted by distance |
| Search | Full-text stall search with cuisine + SAFE grade filters |
| Map    | OpenStreetMap view of all centres in 10km radius |
| Centre detail | Centre info + stall list with filter chips |
| Stall detail | Grade badge, cuisine, address, completeness score |

## Troubleshooting

**`Connection refused` on emulator**: Make sure the FastAPI server is running with `--host 0.0.0.0`.

**`cleartext not permitted`**: The `usesCleartextTraffic="true"` flag is already set in AndroidManifest.xml for development. For production, deploy to Railway with HTTPS.

**Location not working on emulator**: In Android Studio AVD, go to Extended Controls → Location and set a Singapore coordinate (1.3521, 103.8198).
