# Run AquaFlow on Android (Local)

This repository currently contains:
- backend services (`logic_service`, `api_gateway`)
- a Dart gameplay core package (`mobile_client`)

It does **not** yet include a Flutter Android app shell, so you will create a thin runner app once.

## 1) Install prerequisites (Windows)

1. Install **Flutter SDK (stable)**
   - Download from: https://docs.flutter.dev/get-started/install/windows/mobile
   - Extract to `C:\src\flutter`
   - Add `C:\src\flutter\bin` to PATH

2. Install **Android Studio**
   - Install Android SDK + Platform Tools + latest Android API
   - In Android Studio, install a device image OR use physical phone.

3. Verify tools in a new terminal:

```powershell
flutter --version
adb version
flutter doctor
```

Fix all `flutter doctor` Android issues before continuing.

## 2) Prepare Android phone

1. Enable **Developer options**
2. Enable **USB debugging**
3. Connect by USB and accept RSA prompt on phone
4. Verify:

```powershell
adb devices
flutter devices
```

## 3) Start backend services on your PC

From repo root:

```powershell
./scripts/start_local_services.ps1
```

Or manually:

```powershell
cd logic_service
..\.venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8001
```

```powershell
cd api_gateway
npm install
npm run dev
```

## 4) Get your PC LAN IP

```powershell
ipconfig
```

Use the IPv4 address from your active adapter (example `192.168.1.25`).

## 5) Create Flutter runner app (one-time)

From repo root:

```powershell
flutter create mobile_runner
```

## 6) Link gameplay core package

Edit [mobile_runner/pubspec.yaml](mobile_runner/pubspec.yaml):

```yaml
dependencies:
  flutter:
    sdk: flutter
  http: ^1.2.2
  aquaflow_mobile_core:
    path: ../mobile_client
```

Then run:

```powershell
cd mobile_runner
flutter pub get
```

## 7) Minimal runner screen

Replace [mobile_runner/lib/main.dart](mobile_runner/lib/main.dart) with a small app that:
- sets `baseUrl = 'http://<PC_LAN_IP>:8080'`
- calls `GET /healthz`
- optionally imports `aquaflow_mobile_core` and runs a simple in-memory state action

Important: use LAN IP, **not** `localhost`.

## 8) Run on Android phone

```powershell
cd mobile_runner
flutter run -d <deviceId>
```

Find `<deviceId>` from `flutter devices`.

## 9) Verify connectivity from phone

In phone browser open:
- `http://<PC_LAN_IP>:8080/healthz`

Expected JSON:

```json
{"status":"ok"}
```

If this fails:
- ensure phone and PC are on same Wi-Fi
- ensure Windows Firewall allows ports `8080` and `8001`
- ensure gateway terminal is still running

## 10) Notes for this codebase

- `mobile_client` is a pure Dart core package, not a complete app by itself.
- Auth flow in `api_gateway` expects Apple/Google provider tokens for `/api/v1/auth/signin`.
- For local UI smoke testing, start with `/healthz` and core gameplay package integration first.
