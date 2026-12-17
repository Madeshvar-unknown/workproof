# Summary.md — WorkProof Build Status

**State:** toolchain ready, project scaffolded, **Phase 1 complete, Phase 2 complete.**
**Repository:** `github.com/Madeshvar-unknown/workproof` (private, `main`)
**Last verified:** 2026-12-16.

---

## 1. Toolchain

| Component | Version | Path |
| :--- | :--- | :--- |
| Flutter SDK | 3.50.3 stable (Dart 3.14.3, DevTools 2.61.0) | `D:\src\flutter` |
| Java (Gradle/JDK) | Microsoft OpenJDK 17.0.21.1 LTS | `C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot` |
| Android SDK | platform `android-36`, build-tools `36.0.0` | `D:\Android` |
| Android cmdline-tools | latest (`sdkmanager`) | `D:\Android\cmdline-tools\latest\bin` |
| Android platform-tools | adb 1.0.41 (37.0.3) | `D:\Android\platform-tools` |

Installed without Android Studio. All SDK licenses accepted.

**User environment variables**

- `JAVA_HOME` = `C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot`
- `ANDROID_HOME` = `ANDROID_SDK_ROOT` = `D:\Android`
- `Path` += `D:\src\flutter\bin`, `D:\Android\cmdline-tools\latest\bin`, `D:\Android\platform-tools`

## 2. Verification evidence

```
[✓] Flutter (Channel stable, 3.50.3, on Microsoft Windows [Version 10.0.26300.10251])
[✓] Windows Version (Windows 11 or higher, 26H2, 2009)
[✓] Android toolchain - develop for Android devices (Android SDK version 36.0.0)
[✓] Chrome - develop for the web
[✓] Visual Studio - develop Windows apps (Visual Studio Build Tools 2022 17.14.45)
[✓] Connected device (3 available)
[✓] Network resources
• No issues found!
```

`flutter config --android-sdk D:\Android` applied. `flutter analyze` on the scaffolded project: **No issues found!**

## 3. Project

Created with `flutter create --org com.workproof.app --platforms android workproof`.

| Field | Value |
| :--- | :--- |
| Package name | `workproof` |
| Android namespace / applicationId | `com.workproof.app.workproof` |
| JVM / Kotlin target | 17 |
| Platforms | Android only |
| Version | `1.0.0+1` |
| Entry point | `lib/main.dart` (ProviderScope + theme; no data logic) |

### Phase 1 deliverables (done)

| Area | Files |
| :--- | :--- |
| Core | `core/constants/app_colors.dart` (canvas `#F7F8FA`, surface `#FFFFFF`, hairline `#E4E7EC`, safety orange `#EA580C`), `app_limits.dart`, `core/theme/app_theme.dart` (Material 3, light industrial), `core/utils/date_formatter.dart`, `core/utils/file_helper.dart` |
| Data | `data/db/app_database.dart` (v1 schema, `PRAGMA foreign_keys = ON`), `data/models/{project,photo,business_profile}_model.dart`, `data/repositories/{project,photo,settings}_repository.dart` |
| State | `providers/project_providers.dart` (`AsyncNotifier` job list, reloaded after each mutation) |
| UI | `ui/dashboard/dashboard_screen.dart`, `ui/dashboard/new_project_screen.dart` |
| Android | Manifest: only `INTERNET`, `ACCESS_FINE/COARSE_LOCATION`, `BILLING`; `allowBackup="false"`, `fullBackupContent="false"`, label `WorkProof` |

Behaviour wired: `WP-0001…` report numbers from a durable counter (never reused after a delete), Active/Signed tabs with search, “X of 3 Free Jobs Used” meter, create/edit/delete with confirmation, project delete removes `jobs/<id>/`, photo delete removes original/stamped/thumb, and any edit to a signed job deletes the signature PNG, clears the signer fields, bumps `revision_number` and reverts to `active` (SnackBar: “Report modified (Rev #N)…”).

### Phase 2 deliverables (done)

| Area | Files |
| :--- | :--- |
| Services | `services/location_service.dart` (`LocationFix` + `LocationService.resolve()`; 5s GPS, 3s geocode, every failure returns a fix and never throws), `services/photo_stamp_service.dart` (`StampRequest`/`StampedPhoto`, `prepare()` resolves plugin-bound folders, `process()` → `Isolate.run`) |
| Core | `core/utils/stamp_text.dart` (ASCII folding + banner-width fitting that mirrors `drawString`), `date_formatter.dart` gains `clockTime()` / `currentOffsetMinutes()` |
| State | `providers/photo_providers.dart` (`photoListProvider` per job, `addPhoto`/`setStarred`/`updateNote`/`deletePhoto`, `groupedPhotosProvider`), `projectByIdProvider` |
| UI | `ui/workspace/workspace_screen.dart`, `ui/workspace/photo_grid_item.dart`, `ui/workspace/photo_detail_sheet.dart`; dashboard now opens the workspace on card tap and keeps Edit in the card menu |

Flagship behaviour: BEFORE/DURING/AFTER tabs over a 300px thumbnail grid (tap to star/unstar for the Quick Report, tap card for the viewer with stamped/original toggle, note editing and delete); capture = picker (1600px, q88) → bounded location → isolate stamping (`bakeOrientation`, 11% banner, q82 stamped, 300px thumb) → row insert, with the three files cleaned up if any step fails. The banner prints `2026-10-24 14:32 (UTC-05:00) | Job: Unit 4B Leak Repair`, `Address: … (Geocoded|Project Address)` and `GPS: 34.0522 N, 118.2437 W (+/- 8m)` / `GPS: Unavailable - Indoor/Offline` / `GPS: Unavailable - Permission Denied`. Auto-starring of the first two Before and two After photos stays in `PhotoRepository.insert`.

### Verification

```
flutter analyze  -> No issues found!  (7.5s)
flutter test     -> All tests passed! (24 tests: formatters, model round-trips,
                    ASCII sanitiser + banner fitting, stamp pipeline/banner pixels,
                    dashboard smoke)
```

**Debug APK:** built successfully in CI. `.github/workflows/build-apk.yml` runs `flutter pub get` → `flutter build apk --debug` on `ubuntu-latest` and uploads `workproof-debug-apk` (84.3 MB) as a workflow artifact. The workflow runs on every push to `main` and on `workflow_dispatch`. Each run also attaches the same APK to the rolling prerelease tag `latest-build` (`github.com/Madeshvar-unknown/workproof/releases/tag/latest-build`), which opens as a direct download on a phone without a GitHub session.

**Remaining gap:** `flutter build apk --debug` still fails on this machine - the Gradle wrapper (9.5.0) is not cached and `services.gradle.org` is unreachable, so Gradle cannot download its distribution. Use the CI artifact for device installs until that is resolved, and note that no Android device/emulator is installed for an on-device CRUD pass.

**SDK note:** Flutter 3.50 deprecates `package:flutter/material.dart`, so the app imports `package:material_ui/material_ui.dart` (the official Material library, now a direct dependency). `cupertino_icons` and the stray `material_ui`-era template leftovers were removed; direct dependencies are exactly the Phase 1 set plus `material_ui`.

## 4. Documents

| File | Role |
| :--- | :--- |
| `PLAN.md` | Full master execution plan — product copy rules, file tree, schema, workflows, monetization. Source of truth. |
| `AGENTS.md` | Strict engineering rules: locked packages, permissions, architecture, disk hygiene, signature invalidation, copy guardrails. |
| `PHASES.md` | The six phase prompts (Section 8 of `PLAN.md`, verbatim) with an index and per-phase exit gates. |
| `Summary.md` | This file — environment and build status. |
| `Work.txt` | Original source document, left untouched. |

## 5. Setup notes

- The JDK MSI's first `winget` run was cancelled at the UAC prompt; the retry succeeded. No fallback install was needed.
- Bare `java -version` still reports Oracle JDK 26, which precedes JDK 17 on `Path`. Harmless: Flutter and Gradle use `JAVA_HOME`, pinned to 17. JDK 26 would break the Gradle/AGP versions the Flutter 3.50 templates use.
- A duplicate `adb` from a winget `Google.PlatformTools` package was removed from `Path` (the package itself remains installed) to clear the "multiple adb binaries" warning from `flutter doctor`.
- `D:\src\flutter_windows_3.50.3-stable.zip` (1.74 GB) was kept as a re-extract source. Safe to delete to reclaim space.
- Open a **new terminal** before running Phase 1 so the updated environment variables are visible.

## 6. Next

Run the Phase 3 prompt from `PHASES.md`: `flutter pub add signature`, then the Business Profile (name, phone, email, licence, "Include Exact GPS on PDF", logo → `branding/business_logo.png`), `signature_dialog.dart` (printed name, role, acknowledgment text, finger pad → `jobs/<id>/signature/sig_rev_<N>.png`, status `completed` + `signed_at_utc`) and the revision-banner check inside the workspace. Phase 2 already returns the revoked revision from every photo mutation and shows “Report modified (Rev #N)…” in the workspace, so Phase 3 only has to add the signing side.
