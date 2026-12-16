# MASTER EXECUTION PLAN & ARCHITECTURE: WorkProof (v3)
*The Offline-First Job Photo Documentation, Client Acknowledgment & PDF Report Engine*

---

## 1. Product Identity, Wedge & Copy Guardrails

* **App Name (Play Store Title, 26/30 chars):** `WorkProof: Job Photo & PDF`
* **Short Description (74/80 chars):** `Timestamped job photos, client sign-off & work completion PDFs in seconds.`
* **Category & Target Audience:** Business / Productivity — **18+ Only**.
* **Primary Marketing Wedge (V1):** Rental property maintenance/turnover contractors, end-of-tenancy cleaning crews, mobile detailers, pressure washers, and solo handymen who report completed work to remote landlords, property managers, or homeowners.
* **Core Value Proposition:** *"Works offline on the job site. No account required. Take Before/During/After photos, capture client acknowledgment, and attach a clean PDF report to your invoice or WhatsApp."*

### Strict Terminology & Liability Guardrails
Never claim cryptographic or legal verification that the device hardware cannot guarantee:

| Forbidden Terms (Never Use in UI or Store Copy) | Required Replacement Terms |
| :--- | :--- |
| Tamper-Proof Camera / Tamper-Proof Evidence | Timestamped Job Camera / Organized Work Documentation |
| Legally Verified Signature / Certified Proof | Client Acknowledgment / On-Screen Sign-Off |
| Eliminate Payment Disputes / Guaranteed Payment | Help Resolve Payment Disputes / Professional Job Reports |
| Certified GPS Coordinates | Device-Reported Location |

---

## 2. Complete Project Directory Structure

OpenCode must strictly follow this modular file tree and never dump multiple screens, services, or database logic into `main.dart`:

```text
workproof/
├── android/
│   └── app/src/main/AndroidManifest.xml
├── assets/
│   └── fonts/                      # Optional clean sans-serif TTF for PDF rendering
├── lib/
│   ├── main.dart                   # App entry point, ProviderScope, theme setup
│   ├── core/
│   │   ├── constants/
│   │   │   ├── app_colors.dart     # Dark Slate (#0F172A), Surface (#1E293B), Amber (#F59E0B)
│   │   │   └── app_limits.dart     # Free tier max jobs = 3, max quick-report photos = 4
│   │   ├── theme/
│   │   │   └── app_theme.dart      # Material 3 industrial high-contrast theme
│   │   └── utils/
│   │       ├── date_formatter.dart # UTC + timezone offset human-readable formatting
│   │       └── file_helper.dart    # Safe directory creation & file deletion helpers
│   ├── data/
│   │   ├── db/
│   │   │   └── app_database.dart   # sqflite initialization, PRAGMA foreign_keys = ON, migrations
│   │   ├── models/
│   │   │   ├── project_model.dart
│   │   │   ├── photo_model.dart
│   │   │   └── business_profile_model.dart
│   │   └── repositories/
│   │       ├── project_repository.dart
│   │       ├── photo_repository.dart
│   │       └── settings_repository.dart
│   ├── services/
│   │   ├── location_service.dart       # Foreground GPS (5s timeout) + try/catch reverse geocoding
│   │   ├── photo_stamp_service.dart    # Isolate.run() EXIF bake, 1600px stamp, 300px thumb
│   │   ├── pdf_report_service.dart     # Quick Report (1-page) & Standard Report (Multi-page)
│   │   ├── backup_service.dart         # Local ZIP export & restore with manifest verification
│   │   └── subscription_service.dart   # RevenueCat wrapper + debug override toggle
│   ├── providers/
│   │   ├── project_providers.dart      # Active/completed projects state & revision invalidation
│   │   ├── photo_providers.dart        # Per-project photos grouped by stage
│   │   ├── settings_providers.dart     # Business profile & global preferences
│   │   └── subscription_providers.dart # isProProvider & Offerings state
│   └── ui/
│       ├── dashboard/
│       │   ├── dashboard_screen.dart   # Screen 1: Job list, search, free-tier counter
│       │   └── new_project_dialog.dart # Create/edit project modal
│       ├── workspace/
│       │   ├── workspace_screen.dart   # Screen 2: Before/During/After tabs, revision banner
│       │   ├── photo_grid_item.dart    # Fast 300px thumbnail card + Quick Report star toggle
│       │   └── photo_detail_sheet.dart # View stamped/original photo, edit note, delete
│       ├── signature/
│       │   └── signature_dialog.dart   # Screen 3: Printed name + finger canvas + legal text
│       ├── pdf_preview/
│       │   └── pdf_preview_screen.dart # Screen 4: Quick vs Standard toggle, GPS toggle, Share
│       ├── settings/
│       │   └── settings_screen.dart    # Screen 5: Business branding, ZIP backup/restore
│       └── paywall/
│           └── paywall_screen.dart     # Screen 6: Monthly/Annual plans, Restore, Legal links
├── AGENTS.md
├── PLAN.md
└── pubspec.yaml
```

### On-Device Sandbox File Layout (`getApplicationDocumentsDirectory()`)
```text
app_flutter/
├── branding/
│   └── business_logo.png
└── jobs/
    └── <project_id>/
        ├── originals/
        │   └── <photo_id>_orig.jpg     # Unmodified 1600px capture
        ├── stamped/
        │   └── <photo_id>_stamped.jpg  # 1600px image with burned-in bottom metadata bar
        ├── thumbs/
        │   └── <photo_id>_thumb.jpg    # 300px thumbnail for 60fps grid scrolling
        └── signature/
            └── sig_rev_<N>.png         # Client signature PNG tied to revision N
```

---

## 3. Technical Stack & Exact Permissions

### Allowed Packages (Install via `flutter pub add`)
* **State & Core:** `flutter_riverpod`, `sqflite`, `path`, `path_provider`, `uuid`, `intl`
* **Camera & Location:** `image_picker`, `geolocator`, `geocoding`, `image`
* **Signatures & PDFs:** `signature`, `pdf`, `printing`, `share_plus`
* **Backup & Links:** `archive`, `file_picker`, `url_launcher`
* **Monetization:** `purchases_flutter` (RevenueCat)

*(Strictly NO `build_runner`, NO `isar`, NO `drift`, NO `riverpod_generator`, and NO raw `camera` plugin).*

### Exact `android/app/src/main/AndroidManifest.xml` Configuration
```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <!-- Required for RevenueCat billing, reverse-geocoding, and opening legal links -->
    <uses-permission android:name="android.permission.INTERNET" />

    <!-- Foreground-only location: requested ONLY when snapping a job photo -->
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />

    <!-- Google Play Billing -->
    <uses-permission android:name="com.android.vending.BILLING" />

    <application
        android:label="WorkProof"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher"
        android:allowBackup="false"
        android:fullBackupContent="false">
        <!-- Keep existing Activity and meta-data tags generated by Flutter -->
    </application>
</manifest>
```
* **Why `android:allowBackup="false"`?** Prevents unencrypted client photos from silently uploading to cloud auto-backups without explicit user action. Users control backups via the built-in ZIP exporter.
* **Why no `CAMERA` or `STORAGE` permissions?** `image_picker` delegates to the system camera intent, and `file_picker` / `share_plus` use the Android Storage Access Framework.

---

## 4. Local Database Schema (`sqflite` v3)

In `app_database.dart`, always execute `await db.execute('PRAGMA foreign_keys = ON;');` inside `onConfigure`.

```sql
CREATE TABLE projects (
    id TEXT PRIMARY KEY,
    report_number TEXT NOT NULL,           -- e.g., 'WP-0001'
    name TEXT NOT NULL,                    -- e.g., 'Unit 4B Bathroom Leak Repair'
    work_order TEXT,                       -- Optional WO/Invoice reference
    client_name TEXT NOT NULL,
    client_phone TEXT,
    address TEXT NOT NULL,                 -- Manual job address fallback
    notes TEXT,                            -- Summary of work completed
    status TEXT NOT NULL DEFAULT 'active', -- 'active' | 'completed'
    revision_number INTEGER NOT NULL DEFAULT 1,
    signer_name TEXT,
    signer_role TEXT,                      -- e.g., 'Homeowner', 'Property Manager', 'Tenant'
    signature_path TEXT,
    signed_at_utc INTEGER,
    created_at_utc INTEGER NOT NULL,
    updated_at_utc INTEGER NOT NULL
);

CREATE TABLE photos (
    id TEXT PRIMARY KEY,
    project_id TEXT NOT NULL,
    stage TEXT NOT NULL,                   -- 'before' | 'during' | 'after'
    original_path TEXT NOT NULL,
    stamped_path TEXT NOT NULL,
    thumb_path TEXT NOT NULL,
    captured_at_utc INTEGER NOT NULL,
    timezone_offset_minutes INTEGER NOT NULL,
    latitude REAL,                         -- NULLABLE (never block photo save!)
    longitude REAL,                        -- NULLABLE
    location_accuracy_m REAL,              -- NULLABLE
    location_status TEXT NOT NULL DEFAULT 'unavailable', -- 'precise'|'approximate'|'unavailable'|'denied'
    address TEXT,                          -- Resolved street address or fallback
    address_source TEXT NOT NULL DEFAULT 'none', -- 'geocoder' | 'project_fallback' | 'none'
    note TEXT,
    include_in_quick_report INTEGER NOT NULL DEFAULT 0, -- 1 = selected for 1-page Quick Report
    FOREIGN KEY (project_id) REFERENCES projects (id) ON DELETE CASCADE
);

CREATE INDEX idx_photos_project_stage ON photos (project_id, stage);

CREATE TABLE settings (
    key TEXT PRIMARY KEY,
    value TEXT
);
```

### Mandatory Integrity Rules in Repository Layer
1. **Disk Cleanup Rule:** Deleting a photo row **must** delete `original_path`, `stamped_path`, and `thumb_path` from disk. Deleting a project row **must** recursively delete `app_flutter/jobs/<project_id>/`.
2. **Signature Invalidation Rule:** If a project has `status == 'completed'` (already signed) and the user adds a photo, deletes a photo, edits a photo note, or modifies the project's work summary/address:
   * Delete the old `signature_path` file from disk.
   * Set `status = 'active'`, `signer_name = NULL`, `signer_role = NULL`, `signature_path = NULL`, `signed_at_utc = NULL`.
   * Increment `revision_number = revision_number + 1`.
   * Show a SnackBar: *"Report modified (Rev #N). Client acknowledgment was cleared and must be re-signed."*

---

## 5. Core Workflows & Engineering Specifications

### A. Non-Blocking Camera & Isolate Stamping Pipeline (`photo_stamp_service.dart`)
1. **Capture:** Call `ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, maxHeight: 1600, imageQuality: 88)`.
2. **Location Query (Non-Blocking):**
   * Check permission via `Geolocator`. If denied, set `location_status = 'denied'`.
   * If granted, call `Geolocator.getCurrentPosition()` with `timeLimit: const Duration(seconds: 5)`.
   * If coordinates are obtained, run `placemarkFromCoordinates()` inside a `try/catch` with a 3-second timeout.
   * **Fallback:** If geocoding fails or is offline, fall back to the project's manually entered `address` (`address_source = 'project_fallback'`).
3. **Background Image Processing (`Isolate.run()`):**
   * Decode captured bytes using the pure-Dart `image` package (`^4.x`).
   * **Fix EXIF rotation first:** `final oriented = img.bakeOrientation(decoded);`
   * Save unmodified `oriented` copy to `originals/<id>_orig.jpg`.
   * Draw a dark semi-transparent bottom banner (`height = (oriented.height * 0.11).round()`, `color = ColorRgba8(15, 23, 42, 215)`).
   * Render **ASCII-sanitized** metadata lines using `img.drawString` (using built-in `img.arial24` / `img.arial14` depending on image width):
     * **Line 1:** `2026-10-24 14:32 (UTC-05:00) | Job: Unit 4B Leak Repair`
     * **Line 2:** `Address: 142 Elm St, Unit 4B (Project Address)` *(or Geocoded Address)*
     * **Line 3:** `GPS: 34.0522 N, 118.2437 W (+/- 8m)` *(or `GPS: Unavailable - Indoor/Offline`)*
   * Encode stamped JPEG (`quality: 82`) to `stamped/<id>_stamped.jpg`.
   * Resize a copy to width `300px` (`img.copyResize`) and save to `thumbs/<id>_thumb.jpg`.
   * Auto-flag the first 2 `before` and first 2 `after` photos of a project with `include_in_quick_report = 1` (up to 4 total).

### B. Dual-Mode PDF Engine (`pdf_report_service.dart`)
The user can toggle between two report modes on the **PDF Preview Screen**, plus toggle **`Show Exact GPS Coordinates on PDF` (ON/OFF)**:

1. **Quick Report (1-Page Executive Summary):**
   * Designed to fit cleanly on **1 single page** for fast invoice attachment.
   * **Header:** Business Logo (Pro), Business Name/Phone/License, Report No (`WP-0001 • Rev 1`), Client & Property Details.
   * **Highlight Photos (Max 4):** 2x2 grid showing up to 4 starred (`include_in_quick_report == 1`) photos with stage badge (`BEFORE` / `DURING` / `AFTER`), capture time, and 1-line note. (If the project has >4 total photos, prints a subtle note: *"Showing 4 of N total documented photos. Use Standard Report for full gallery."*)
   * **Work Completed Summary:** Project `notes` rendered cleanly.
   * **Client Acknowledgment Box:** Signer name, role, signature PNG, and signed timestamp (or blank sign-off lines if unsigned).
2. **Standard Report (Multi-Page Complete Documentation):**
   * Uses `pw.MultiPage` to automatically flow across as many pages as needed.
   * **Header & Summary** on Page 1.
   * **Grouped Photo Sections:** Separate headers for **BEFORE**, **DURING**, and **AFTER** (skips empty stages). Renders a clean 2-column grid with each photo, timestamp, note, and (if GPS toggle is ON and coordinates exist) a clickable `https://maps.google.com/?q=lat,lng` link.
   * **Client Acknowledgment Box** at the end of the report + page numbers (`Page X of Y`) in the footer.
   * **Watermark Rule:** If `isPro == false`, prints `"Generated with WorkProof — Job Photo & Completion PDF App"` in the footer of every page.

### C. Portable Local Backup & Restore (`backup_service.dart`)
* **Export Backup:** Packages `projects`, `photos`, and `settings` tables as JSON files alongside the `jobs/` and `branding/` folders into `WorkProof_Backup_YYYY-MM-DD.zip` with a `manifest.json` (schema version + file count), then opens the native share sheet (`share_plus`) so the user can save it to Google Drive or local storage. Displays a clear reminder: *"This archive contains unencrypted client photos and addresses. Store it in a secure location."*
* **Restore Backup:** Uses `file_picker` to let the user select a `.zip` file, verifies `manifest.json` exists, restores files into `app_flutter/`, and merges/restores SQLite rows inside a single database transaction.

---

## 6. Monetization, Data Safety & Launch Checklist

### Free vs. Pro Tier & Pricing
```text
┌────────────────────────────────────────┬────────────────────────────────────────┐
│               FREE TIER                │                PRO TIER                │
├────────────────────────────────────────┼────────────────────────────────────────┤
│ • Up to 3 stored jobs                  │ • Unlimited stored jobs                │
│ • Unlimited stamped photos per job     │ • Custom business logo & header info   │
│ • Quick (1-Page) & Standard PDF export │ • Remove "Generated with WorkProof"    │
│   (with subtle footer watermark)       │   footer watermark                     │
│ • Full Local ZIP Backup & Restore      │ • On-screen Client Acknowledgment      │
│ • No custom logo or on-screen sign-off │   (Sign-on-Glass) capture              │
└────────────────────────────────────────┴────────────────────────────────────────┘
```
* **Launch SKUs (RevenueCat):**
  * `workproof_pro_monthly`: **$4.99 / Month**
  * `workproof_pro_annual`: **$39.99 / Year** (`$3.33/mo` — **Save 33%** badge, highlighted as default)

### Accurate Google Play Console "Data Safety" Declaration
* **Does your app collect or share user data?** **YES.**
* **Location (Precise & Approximate):**
  * **Collected:** Yes (saved into job photo metadata on device; user-controlled).
  * **Shared:** Coordinates are sent to the OS/Google Geocoder API when resolving a street address online. Job PDFs are only shared when the user explicitly triggers the system Share sheet.
  * **Ephemeral?** **NO** (stored persistently in the user's project until deleted).
* **Financial Info (Purchase History) & App Info/Device IDs:**
  * **Collected & Shared:** Yes, via RevenueCat SDK strictly for subscription validation and purchase restoration.
* **Encrypted in transit?** **YES** (HTTPS for RevenueCat and Geocoder).
* **Data Deletion Mechanism:** Users can delete any photo or project (and all associated files) directly inside the app at any time; no server account exists.

---

## 7. `AGENTS.md` Rules (Save as `AGENTS.md` in Project Root)

```markdown
# AGENTS.md — Strict Engineering Rules for WorkProof

You are building **WorkProof**, an offline-first Android Flutter app for contractors to capture timestamped Before/During/After job photos, collect client acknowledgment signatures, and generate PDF completion reports.

## 1. Locked Tech Stack
- **Allowed Packages Only:** `flutter_riverpod` (NO codegen), `sqflite`, `path`, `path_provider`, `uuid`, `intl`, `image_picker`, `geolocator`, `geocoding`, `image`, `signature`, `pdf`, `printing`, `share_plus`, `archive`, `file_picker`, `purchases_flutter`, `url_launcher`.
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
```

---

## 8. Step-by-Step 6-Phase OpenCode Prompts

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
