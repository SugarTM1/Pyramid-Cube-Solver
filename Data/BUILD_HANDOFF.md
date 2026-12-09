# Predare pentru buildul final

Versiune: **1.2.1+8**, 8 noiembrie 2026. Proiectul complet este în `App`. Intrare manuală pe modelul 3D, meniu alb/albastru animat și editor fără bara de jos. Scanarea și permisiunile camerei au fost eliminate la cererea utilizatorului.

## Android, pe această mașină

1. Deschide PowerShell în directorul `App`.
2. Rulează `flutter doctor --android-licenses`, citește și acceptă personal licențele necesare. Aceste acorduri nu au fost acceptate automat.
3. Rulează `powershell -NoProfile -File tool/preflight.ps1`. Raportul este `Data/BUILD_PREFLIGHT.json`. Verificarea validează asseturile, configurarea și cheia fără a afișa parole sau a genera pachete. Orice problemă rămasă trebuie rezolvată înaintea buildului.
4. Rulează `flutter pub get --enforce-lockfile` pentru versiunile livrate.
5. Buildul final, executat de utilizator: `flutter build appbundle --release`.
6. Rezultatul normal este `App/build/app/outputs/bundle/release/app-release.aab`.

Cheia existentă și `android/key.properties` sunt deja conectate la release; păstrează o copie privată pentru actualizări. Nu le publica și nu le înlocui. Nu modifica package ID `com.sugardev.pyramid_cube_solver`. Dacă ai distribuit deja un build cu versionCode 8 sau mai mare, crește numărul de după `+` din pubspec înaintea următoarei distribuiri.

## iOS, pe Mac

Copiază proiectul pe Mac, instalează Flutter/Xcode și CocoaPods, apoi rulează `flutter pub get --enforce-lockfile`. Configurarea Podfile și fișierele xcconfig sunt livrate. Deschide `ios/Runner.xcworkspace`, alege echipa Apple și provisioning pentru `com.sugardev.pyramidCubeSolver`. Rulează compilarea pe Mac conform distribuției dorite. Sursele țintesc iOS 14+. Nu a fost efectuat niciun build iOS aici.

## Verificare pe telefon înainte de distribuție

- Intrare manuală a unei stări reale, corecție cu Undo, rezolvare și parcurgere fizică a soluției.
- Reluarea după închidere de la pasul confirmat, import/export prin picker/share nativ și text mărit.

Aceste verificări fizice rămân neefectuate. Datele sintetice și preview-ul web nu le înlocuiesc.

## Artefacte livrate

- App: surse Flutter, platforme Android/iOS/web, asseturi offline, iconuri originale, configurarea semnării și versiuni fixate în pubspec.lock.
- App/tool/preflight.ps1: verificare înaintea buildului; generatoarele independente ale geometriei/tabelelor sunt păstrate în același director.
- Data/SOURCE_MANIFEST.json: inventar cu SHA-256 pentru sursele/configurările publice și asseturi; exclude cheile și fișierele locale generate.
- Data/VERIFICATION.md: probele reale și limitele verificărilor; Data/Screenshots: patru capturi reale ale aplicației; Data/QA: probe separate și etichetate.
- Data/PRIVACY.md, LICENSES.md și Licenses: comportamentul local și licențele.

Analiza codului și compilarea web finală au trecut. Dependențele au fost restaurate cu lockfile obligatoriu. Preflight confirmă configurarea și cheia, dar raportează licențele Android încă neacceptate. Nu s-au generat APK/AAB și nu s-a publicat nimic. Materialele publice de magazin/privacy țin de etapa Launch.

For optional Android purchases, configure the Google Play product as described in PREMIUM_SETUP.md. A verification URL is required only for iOS.

Android ad setup, consent messaging and Play declarations: ADMOB_SETUP.md.
