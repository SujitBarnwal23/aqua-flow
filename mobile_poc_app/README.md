# AquaFlow Offline Android POC App

This module is a standalone Flutter app for client demos.

## What this demo includes

- Fully offline gameplay using local bundled levels.
- 20 deterministic levels in `assets/levels/offline_levels.json`.
- No backend calls and no AI dependency.
- Smooth transitions and animated liquid visuals.
- Runtime shader background (`assets/shaders/liquid_warp.frag`).
- Undo, redo, restart, and direct level selection.

## Build one APK (Windows)

From repository root:

```powershell
./scripts/build_offline_poc_apk.ps1
```

Debug build:

```powershell
./scripts/build_offline_poc_apk.ps1 -Debug
```

The script will:

1. Ensure Flutter is available.
2. Generate Android scaffolding with `flutter create --platforms=android .` if needed.
3. Run `flutter pub get`.
4. Build a single APK.

## APK output

- Release: `mobile_poc_app/build/app/outputs/flutter-apk/app-release.apk`
- Debug: `mobile_poc_app/build/app/outputs/flutter-apk/app-debug.apk`
