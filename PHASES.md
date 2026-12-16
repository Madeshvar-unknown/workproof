# PHASES.md — WorkProof Execution Phases

The six build phases for WorkProof, in execution order. Run **one phase at a time** in OpenCode. Each prompt already instructs the agent to read `PLAN.md` and `AGENTS.md` first, and by AGENTS.md §2 rule 7 no phase is finished until `flutter analyze` is clean.

`PLAN.md` is the source of truth; this file is its Section 8 reproduced verbatim so the two cannot drift.

| Phase | Scope | Exit gate |
| :--- | :--- | :--- |
| 1 | Core architecture, SQLite v3 & job dashboard | `flutter analyze` clean; project CRUD + auto report numbers (WP-0001…) work |
| 2 | Non-blocking GPS, isolate photo stamping & workspace UI | photo save never blocks on GPS; 300px thumbs keep the grid smooth |
| 3 | Business profile, sign-on-glass & revision integrity | editing a signed job clears the signature, bumps `revision_number`, reverts to `active` |
| 4 | Dual-mode PDF engine (Quick 1-page & Standard multi-page) | both modes render; footer watermark appears only when `isPro == false` |
| 5 | Local ZIP backup & restore engine | export → wipe → restore round-trip preserves rows and files |
| 6 | RevenueCat paywall & free-tier gates | all four gates enforced; Restore Purchases works |

---

## Phase Prompts (verbatim from PLAN.md Section 8)

### Initial Terminal Setup
```bash
flutter create --org com.workproof.app --platforms android workproof
cd workproof
```
*(Save this document as `PLAN.md` and Section 7 as `AGENTS.md` in the root of `workproof/`, then run each phase prompt below one at a time in OpenCode).*

### Phase 1 Prompt: Core Architecture, SQLite v3 & Job Dashboard
```text
Read PLAN.md and AGENTS.md carefully. Execute Phase 1:
1. Run `flutter pub add flutter_riverpod sqflite path path_provider uuid intl` and configure `android/app/src/main/AndroidManifest.xml` with the exact permissions and `allowBackup="false"` settings from PLAN.md.
2. Create the core theme (`app_colors.dart`, `app_theme.dart` with dark slate #0F172A and amber #F59E0B industrial styling), `app_limits.dart`, `date_formatter.dart`, and `file_helper.dart`.
3. Implement `app_database.dart` with `PRAGMA foreign_keys = ON` and the exact `projects`, `photos`, and `settings` tables from PLAN.md.
4. Implement `ProjectModel`, `PhotoModel`, `BusinessProfileModel`, and their repositories (`project_repository.dart`, `photo_repository.dart`, `settings_repository.dart`), including automatic disk cleanup on delete and the Signature Invalidation Rule (incrementing `revision_number` and clearing signature when a completed project is modified).
5. Build `dashboard_screen.dart` and `new_project_dialog.dart`: display active/completed jobs, search bar, free-tier usage indicator ("X of 3 Free Jobs Used"), create/edit/delete project, and auto-generated report numbers (WP-0001, WP-0002, etc.).
6. Run `flutter analyze` and fix all issues.
```

### Phase 2 Prompt: Non-Blocking GPS, Isolate Photo Stamping & Workspace UI
```text
Read PLAN.md and AGENTS.md. Execute Phase 2:
1. Run `flutter pub add image_picker geolocator geocoding image`.
2. Build `location_service.dart`: request foreground location permission with a clear rationale, fetch position with a 5-second timeout, and run reverse-geocoding with a 3-second timeout. Never throw unhandled exceptions; return a structured result with `locationStatus` ('precise', 'approximate', 'unavailable', 'denied') and fallback support.
3. Build `photo_stamp_service.dart`: inside `Isolate.run()`, decode the image from `image_picker` (maxWidth: 1600, maxHeight: 1600, imageQuality: 88), run `bakeOrientation`, save `originals/<id>_orig.jpg`, draw a proportional dark bottom banner (11% height) with ASCII-sanitized timestamp + timezone offset, address (geocoded or project fallback), and GPS coordinates + accuracy (or 'Unavailable'), save `stamped/<id>_stamped.jpg` (quality 82), and save a 300px `thumbs/<id>_thumb.jpg`. Auto-mark up to the first 2 Before and 2 After photos with `include_in_quick_report = 1`.
4. Build `workspace_screen.dart`, `photo_grid_item.dart`, and `photo_detail_sheet.dart`: 3 tabs (BEFORE, DURING, AFTER), fast thumbnail grid, star toggle for Quick Report inclusion (max 4 per project), full-screen viewer with toggle to inspect original vs stamped image, note editing, and photo deletion.
5. Run `flutter analyze` and fix all issues.
```

### Phase 3 Prompt: Business Profile, Sign-on-Glass & Revision Integrity
```text
Read PLAN.md and AGENTS.md. Execute Phase 3:
1. Run `flutter pub add signature`.
2. Build the Business Profile section inside `settings_screen.dart`: allow saving Business Name, Phone, Email, License/Registration Number, default preference for 'Include Exact GPS on PDF', and picking a Company Logo via `image_picker` (saved to `app_flutter/branding/business_logo.png`).
3. Build `signature_dialog.dart` (Client Acknowledgment): require Printed Name, optional Signer Role ('Homeowner', 'Property Manager', 'Tenant'), display the acknowledgment text ("I acknowledge that the work documented in this report was inspected and completed as described"), provide a finger signature pad (`signature` package), save a transparent PNG to `jobs/<project_id>/signature/sig_rev_<N>.png`, and mark the project `status = 'completed'` with `signed_at_utc`.
4. Verify in `workspace_screen.dart` that modifying any photo or project note after signing triggers the Signature Invalidation Rule and displays the revision notice banner.
5. Run `flutter analyze` and fix all issues.
```

### Phase 4 Prompt: Dual-Mode PDF Engine (Quick 1-Page & Standard Multi-Page)
```text
Read PLAN.md and AGENTS.md. Execute Phase 4:
1. Run `flutter pub add pdf printing share_plus`.
2. Implement `pdf_report_service.dart` supporting two modes:
   - `ReportMode.quick` (strictly 1-page summary with header, up to 4 starred highlight photos in a 2x2 grid, work completed notes, and Client Acknowledgment signature block).
   - `ReportMode.standard` (`pw.MultiPage` full documentation with grouped BEFORE, DURING, and AFTER 2-column photo grids, notes, optional clickable Google Maps links when GPS exists and GPS toggle is enabled, and Client Acknowledgment block).
   - Respect `isPro`: include custom business logo and hide the "Generated with WorkProof" footer watermark only when `isPro == true`.
3. Build `pdf_preview_screen.dart`: segmented toggle between Quick Report (1-Page) and Standard Report (Full), toggle for 'Show Exact GPS Coordinates', live `PdfPreview`, and a primary 'Share PDF (WhatsApp / Email)' button using `share_plus`.
4. Run `flutter analyze` and fix all issues.
```

### Phase 5 Prompt: Local ZIP Backup & Restore Engine
```text
Read PLAN.md and AGENTS.md. Execute Phase 5:
1. Run `flutter pub add archive file_picker`.
2. Implement `backup_service.dart`:
   - `exportBackup()`: serializes `projects`, `photos`, and `settings` tables to JSON, bundles all files under `jobs/` and `branding/` plus a `manifest.json` into `WorkProof_Backup_YYYY-MM-DD.zip` inside a background isolate or async stream, and shares it via `share_plus`.
   - `restoreBackup()`: picks a `.zip` file via `file_picker`, validates `manifest.json`, extracts image/signature files back to `app_flutter/`, and restores SQLite records inside a transaction.
3. Wire up the Backup & Restore cards in `settings_screen.dart` with progress indicators and a security reminder dialog about unencrypted client data.
4. Run `flutter analyze` and fix all issues.
```

### Phase 6 Prompt: RevenueCat Paywall & Free-Tier Gates
```text
Read PLAN.md and AGENTS.md. Execute Phase 6:
1. Run `flutter pub add purchases_flutter url_launcher`.
2. Implement `subscription_service.dart` and `subscription_providers.dart`: wrap RevenueCat (`purchases_flutter`) with graceful offline handling and a `kDebugMode` developer toggle in Settings so Pro features can be tested locally before Play Console SKUs are live.
3. Build `paywall_screen.dart`: display Monthly ($4.99/mo) and Annual ($39.99/yr — highlighted with 'Save 33%' badge), a working 'Restore Purchases' button, clickable Privacy Policy and Terms of Service links (`url_launcher`), and Google Play's required auto-renewal disclosure text.
4. Enforce Free Tier gates cleanly:
   - Gate creating a 4th project on Dashboard (`count >= 3`).
   - Gate the 'Client Acknowledgment (Sign-on-Glass)' button in Workspace.
   - Gate uploading a custom Business Logo in Settings.
   - Add an 'Upgrade to remove watermark & add your logo' banner on the PDF Preview screen for free users.
5. Run `flutter analyze` and ensure zero errors or warnings across the entire repository.
```
