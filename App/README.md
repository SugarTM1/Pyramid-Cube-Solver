# Pyramid Cube Solver

Flutter application for the standard four-color Pyraminx. The first screen is an interactive solid 3D puzzle. Manual entry, exact solving, animated turns, six lessons, a staged learning method, practice, history and local backups share one sticker model.

Requirements: Flutter 3.38.5 or compatible Dart 3.10+, Android SDK, Java 17. Android minimum API 24. The iPhone app requires iOS 15+ and uses portrait orientation; Xcode and a Mac are required to build and test iOS. Dependency versions are pinned in pubspec.lock. Android SDK licenses must be accepted on the build machine before the user's final build.

```sh
flutter pub get
flutter analyze
flutter test
```

Reproduce solver assets from App:

```sh
python tool/geometry.py
dart run tool/generate_table.dart
dart run tool/generate_beginner.dart
```

Use the web preview without generating Android packages:

```sh
flutter build web --release --no-web-resources-cdn --no-wasm-dry-run
python -m http.server 8765 --directory build/web --bind 127.0.0.1
```

Open http://127.0.0.1:8765. This is a Flutter preview; physical solution following and native storage/share require device validation.

Android release signing reads android/key.properties, copied from the user's INFO DATA. Its storeFile resolves relative to android/app, exactly as in Gradle. The valid signing key was created for this application and must be preserved for updates. Keep the properties and key in a secure private backup; both are excluded from Git. No APK or AAB was generated during delivery. Do not commit or distribute signing credentials.

Project documentation, original artwork provenance, dependency licenses, mathematical reports, selected screenshots and verification evidence are in ../Data. QA fixtures are synthetic, kept in ../Data/QA and never seeded into production. Android advertising setup is documented in ../Data/ADMOB_SETUP.md.

The shorter solver route minimizes 120-degree body turns and solves tips separately. The staged learning route uses longer, verified commutator sequences. The player only demonstrates turns; physical completion is confirmed by the user. Only the standard Pyraminx cut is supported.

Current delivery: 1.2.1+8. Colors are entered manually on the interactive 3D model. Camera scanning, its controls and camera permissions have been removed. Saved sessions and confirmed progress remain compatible.

Run the read-only build preflight from App in PowerShell:

```powershell
powershell -NoProfile -File tool/preflight.ps1
```

It checks the pinned source/assets and release signing key without printing secrets or building packages. Android SDK license acceptance remains a user action. Complete instructions and outstanding device checks: ../Data/BUILD_HANDOFF.md.

Android Lifetime Premium uses Google Play Billing directly. See ../Data/PREMIUM_SETUP.md for store setup. On Android, the offer can be closed with the X that appears after 10 seconds, and Restore purchases is in Settings. The iPhone app is free, with no ads or in-app purchases.

The user performs the final Android build:
flutter build appbundle --release
