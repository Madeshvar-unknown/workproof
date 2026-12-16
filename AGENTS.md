# AGENTS.md — Strict Engineering Rules for WorkProof

You are building **WorkProof**, an offline-first Android Flutter app for contractors to capture timestamped Before/During/After job photos, collect client acknowledgment signatures, and generate PDF completion reports.

## 1. Locked Tech Stack
- **Allowed Packages Only:** `flutter_riverpod` (NO codegen), `sqflite`, `path`, `path_provider`, `uuid`, `intl`, `image_picker`, `geolocator`, `geocoding`, `image`, `signature`, `pdf`, `printing`, `share_plus`, `archive`, `file_picker`, `purchases_flutter`, `url_launcher`.
- **Material widgets:** always import `package:material_ui/material_ui.dart` (the official Flutter Material library). Flutter 3.50 deprecates `package:flutter/material.dart`, so that import fails `flutter analyze`.
- **Forbidden Packages:** Do NOT use `isar`, `hive`, `drift`, `riverpod_generator`, `build_runner`, `freezed`, or the raw `camera` plugin.
- **Permissions:** Only `INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, and `com.android.vending.BILLING` are allowed in `AndroidManifest.xml`. Never add `CAMERA`, `READ_MEDIA_IMAGES`, `WRITE_EXTERNAL_STORAGE`, or `MANAGE_EXTERNAL_STORAGE`.

## 2. Mandatory Architecture & Reliability Rules
1. **Modular Structure:** Follow the exact directory layout in `PLAN.md`. Never put database logic, services, or multiple screens inside `main.dart`.
2. **Never Block on GPS:** Location and reverse-geocoding must have strict timeouts (5s for GPS, 3s for geocoding) wrapped in `try/catch`. If permission is denied, GPS times out, or the device is offline, save the photo with `latitude = null`, `location_status = 'unavailable'` (or `'denied'`), and fall back to the project's manual address.
3. **Background Image Processing:** All pixel operations using the `image` package MUST execute inside `Isolate.run()`. Always call `img.bakeOrientation()` first, and sanitize stamp text to printable ASCII so built-in bitmap fonts never render garbled characters.
4. **Disk Hygiene & Foreign Keys:** Enable `PRAGMA foreign_keys = ON` in `sqflite` `onConfigure`. Whenever a photo or project is deleted from SQLite, delete its corresponding image/signature files from disk immediately.
5. **Signature Invalidation:** If a signed (`status == 'completed'`) project is modified (photos added/removed, notes edited, project details changed), automatically delete the signature file, clear signature fields, increment `revision_number`, and revert `status` to `'active'`.
6. **Copy Guardrails:** Never use the words "Tamper-Proof", "Legally Verified", or "Guaranteed". Use "Timestamped", "Device-Reported Location", and "Client Acknowledgment".
7. **Verification:** Run `flutter analyze` at the end of every phase and fix all warnings or errors before finishing.
