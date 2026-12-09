# Pyramid Cube Solver

Enter the four faces of a Pyraminx on an interactive 3D model and follow its shortest solution one turn at a time. Practice on a virtual puzzle or work through six lessons.

The [Flutter project](App/README.md) includes Android, iOS and web targets. [Data](Data) contains the solver verification and platform setup guides. [Launch](Launch) contains the store listing and artwork.

## Run the web app locally

With Flutter installed, run these commands from the repository root.

```sh
cd App
flutter pub get
flutter run -d chrome
```

For Android, set `org.gradle.java.home` in `App/android/gradle.properties` to your JDK 17 installation. The Android Gradle configuration also reads a local `App/android/key.properties` and its associated keystore. Keep those credentials private. See the [build guide](Data/BUILD_HANDOFF.md).

## Reproduce the solver check

From `App`, run `dart tool/simulate_solver.dart` to compare solution lengths against an independent breadth-first search and replay the returned moves. The simulator writes the [verification report](Data/SOLVER_SIMULATION.json).
