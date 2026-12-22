import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/constants/app_limits.dart';
import '../core/utils/date_formatter.dart';
import '../core/utils/file_helper.dart';
import '../core/utils/location_text.dart';
import '../data/models/business_profile_model.dart';
import '../data/models/photo_model.dart';
import '../data/models/project_model.dart';

/// Which report the user asked for.
///
/// [fileSlug] is part of the on-disk name: `WP-0001_quick.pdf`,
/// `WP-0001_full.pdf`.
enum ReportMode {
  quick(
    'quick',
    'Quick Summary',
    '1-page summary with up to 4 highlight photos',
  ),
  full('full', 'Full Report', 'Every Before, During and After photo');

  const ReportMode(this.fileSlug, this.label, this.description);

  final String fileSlug;
  final String label;
  final String description;
}

/// Everything the PDF engine needs, resolved by the caller.
///
/// The headless form (models, plain paths, no plugins) keeps the service
/// testable on the Dart VM: the widget layer resolves the business profile and
/// the job's photos, and the service only reads files and renders.
class PdfReportData {
  const PdfReportData({
    required this.project,
    required this.photos,
    required this.business,
    required this.mode,
    this.showExactGps = true,
    this.isPro = false,
    this.generatedAt,
  });

  final ProjectModel project;
  final List<PhotoModel> photos;
  final BusinessProfileModel business;
  final ReportMode mode;

  /// The Business Profile's "Include Exact GPS on PDF" preference. When false,
  /// coordinates are withheld while time and address still print.
  final bool showExactGps;

  /// Reproducible "generated" timestamp for the header; defaults to now.
  final DateTime? generatedAt;

  /// Pro exports drop the "Generated with WorkProof" footer. Until the paywall
  /// lands this is the free-tier value.
  final bool isPro;

  DateTime get generatedAtUtc => (generatedAt ?? DateTime.now()).toUtc();
}

/// Renders the two report modes with bundled Roboto fonts only.
///
/// No network, no Google Fonts, no `printing` plugin: the bytes are generated
/// on device and written under `jobs/<project_id>/reports/`, ready for the
/// Android share sheet.
class PdfReportService {
  const PdfReportService();

  /// Bundled TTFs (Apache 2.0) declared in `pubspec.yaml`.
  static const String regularFontAsset = 'assets/fonts/Roboto-Regular.ttf';
  static const String boldFontAsset = 'assets/fonts/Roboto-Bold.ttf';

  static Future<pw.Font>? _regularFont;
  static Future<pw.Font>? _boldFont;

  /// Fonts are parsed once per process: a report export should not re-read
  /// 170 KB of TTF on every share.
  static Future<pw.ThemeData> _theme() async => pw.ThemeData.withFont(
    base: await (_regularFont ??= _loadFont(regularFontAsset)),
    bold: await (_boldFont ??= _loadFont(boldFontAsset)),
  );

  static Future<pw.Font> _loadFont(String asset) async =>
      pw.Font.ttf(await rootBundle.load(asset));

  /// Builds a readable, share-safe PDF filename for a job.
  ///
  /// When [projectName] / [clientName] are provided, the filename leads with
  /// the job details and keeps [reportNumber] at the end so files never
  /// overwrite each other:
  /// `Unit-4B-Leak-Repair_Dana-Whitfield_Quick_WP-0001.pdf`.
  static String fileName(
    String reportNumber,
    ReportMode mode, {
    String? projectName,
    String? clientName,
  }) {
    final safeReport = _slug(reportNumber, maxLength: 20);
    final nameSlug = _slug(projectName ?? '', maxLength: 36);
    final clientSlug = _slug(clientName ?? '', maxLength: 24);
    final modeLabel = mode == ReportMode.quick ? 'Quick' : 'Full';

    if (nameSlug.isEmpty && clientSlug.isEmpty) {
      return '${safeReport}_${mode.fileSlug}.pdf';
    }

    final parts = <String>[
      if (nameSlug.isNotEmpty) nameSlug,
      if (clientSlug.isNotEmpty &&
          clientSlug.toLowerCase() != nameSlug.toLowerCase())
        clientSlug,
      modeLabel,
      if (safeReport.isNotEmpty) safeReport,
    ];
    return '${parts.join('_')}.pdf';
  }

  /// The free-tier footer, or null once the job is exported with [Pro].
  /// Kept as a pure rule so the watermark contract is testable without
  /// decoding a compressed PDF content stream.
  static String? watermarkFor(PdfReportData data) =>
      data.isPro ? null : 'Generated with WorkProof';

  /// Renders the PDF in memory.
  Future<Uint8List> build(PdfReportData data) async {
    final businessName = _businessName(data.business);

    final document = pw.Document(
      title:
          '${data.project.reportNumber} · ${data.project.name} · '
          '${data.mode.label}',
      author: businessName,
      creator: 'WorkProof',
      subject: data.project.name,
      theme: await _theme(),
    );

    document.addPage(
      data.mode == ReportMode.quick ? _quickPage(data) : _fullReport(data),
    );

    return document.save();
  }

  /// Renders and writes the report to its canonical job path.
  Future<File> export(PdfReportData data) async {
    final bytes = await build(data);
    final path = await FileHelper.reportFile(
      data.project.id,
      fileName(
        data.project.reportNumber,
        data.mode,
        projectName: data.project.name,
        clientName: data.project.clientName,
      ),
    );

    final file = File(path);
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}

// ---------------------------------------------------------------------------
// Pure selection / formatting rules (unit-tested without any PDF rendering).
// ---------------------------------------------------------------------------

/// The starred photos that go into the Quick Report, oldest first.
///
/// Starring is the product contract (PLAN.md §5B); an unstarred photo never
/// appears in a 1-page summary, and the four-photo budget is enforced here even
/// if the database were to hold more.
List<PhotoModel> quickReportPhotos(Iterable<PhotoModel> photos) {
  final starred = photos.where((photo) => photo.includeInQuickReport).toList()
    ..sort(_chronological);
  return starred.take(AppLimits.quickReportMaxPhotos).toList(growable: false);
}

/// The line printed under a photo, or null when no fix was recorded.
///
/// With the preference off the coordinates are withheld, not rounded: the
/// report still prints the address and time.
String? photoGpsLine(PhotoModel photo, {required bool showExactGps}) {
  if (!photo.hasCoordinates) return null;
  if (!showExactGps) return 'Exact GPS hidden (PDF preference is off)';
  return LocationText.coordinates(
    photo.latitude!,
    photo.longitude!,
    accuracyM: photo.locationAccuracyM,
  );
}

/// Tap target for the coordinates, only when they are actually printed.
String? photoMapUrl(PhotoModel photo, {required bool showExactGps}) {
  if (!showExactGps || !photo.hasCoordinates) return null;
  return LocationText.mapsUrl(photo.latitude!, photo.longitude!);
}

String _slug(String input, {required int maxLength}) {
  final cleaned = input
      .trim()
      .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
      .replaceAll(RegExp(r'-+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  if (cleaned.length <= maxLength) return cleaned;

  final cut = cleaned.substring(0, maxLength);
  final lastDash = cut.lastIndexOf('-');
  final trimmed = (lastDash > maxLength ~/ 2 ? cut.substring(0, lastDash) : cut)
      .replaceAll(RegExp(r'-+$'), '');
  return trimmed;
}

/// Concise breakdown of captured photos across stages, e.g.
/// `5 total (1 Before · 1 During · 3 After)`.
String _stageBreakdown(List<PhotoModel> photos) {
  if (photos.isEmpty) return 'No photos yet';
  final counts = <PhotoStage, int>{
    for (final stage in PhotoStage.values)
      stage: photos.where((photo) => photo.stage == stage).length,
  };
  final parts = <String>[
    if ((counts[PhotoStage.before] ?? 0) > 0)
      '${counts[PhotoStage.before]} Before',
    if ((counts[PhotoStage.during] ?? 0) > 0)
      '${counts[PhotoStage.during]} During',
    if ((counts[PhotoStage.after] ?? 0) > 0)
      '${counts[PhotoStage.after]} After',
  ];
  return parts.isEmpty
      ? '${photos.length} total'
      : '${photos.length} total (${parts.join(' · ')})';
}

/// Date or date range of the photos captured on site, or null when empty.
String? _jobDateRange(List<PhotoModel> photos) {
  if (photos.isEmpty) return null;
  final sorted = photos.toList()..sort(_chronological);
  final first = DateFormatter.date(
    sorted.first.capturedAt,
    sorted.first.timezoneOffsetMinutes,
  );
  final last = DateFormatter.date(
    sorted.last.capturedAt,
    sorted.last.timezoneOffsetMinutes,
  );
  return first == last ? first : '$first – $last';
}

int _chronological(PhotoModel a, PhotoModel b) {
  final byTime = a.capturedAtUtc.compareTo(b.capturedAtUtc);
  return byTime != 0 ? byTime : a.id.compareTo(b.id);
}

// ---------------------------------------------------------------------------
// Palette
// ---------------------------------------------------------------------------

final PdfColor _muted = PdfColor.fromInt(0xFF64748B);
final PdfColor _line = PdfColor.fromInt(0xFFCBD5E1);
final PdfColor _surface = PdfColor.fromInt(0xFFF8FAFC);
final PdfColor _accent = PdfColor.fromInt(0xFFB45309);
final PdfColor _info = PdfColor.fromInt(0xFF0369A1);
final PdfColor _success = PdfColor.fromInt(0xFF047857);

PdfColor _stageColor(PhotoStage stage) => switch (stage) {
  PhotoStage.before => PdfColor.fromInt(0xFFB45309),
  PhotoStage.during => PdfColor.fromInt(0xFF0369A1),
  PhotoStage.after => PdfColor.fromInt(0xFF047857),
};

PdfColor _stageTint(PhotoStage stage) => switch (stage) {
  PhotoStage.before => PdfColor.fromInt(0xFFFEF3C7),
  PhotoStage.during => PdfColor.fromInt(0xFFE0F2FE),
  PhotoStage.after => PdfColor.fromInt(0xFFD1FAE5),
};

// ---------------------------------------------------------------------------
// Pages
// ---------------------------------------------------------------------------

pw.Page _quickPage(PdfReportData data) => pw.Page(
  pageFormat: PdfPageFormat.a4,
  margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 18),
  build: (context) {
    final highlights = quickReportPhotos(data.photos);
    final total = data.photos.length;
    final breakdown = _stageBreakdown(data.photos);

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _companyHeader(data),
        pw.SizedBox(height: 7),
        _rule(),
        pw.SizedBox(height: 8),
        _details(data),
        pw.SizedBox(height: 9),
        _summary(data, maxLines: 4),
        pw.SizedBox(height: 9),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(child: _sectionTitle('HIGHLIGHT PHOTOS')),
            if (total > 0) ...[
              pw.SizedBox(width: 10),
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 3),
                child: pw.Text(
                  breakdown,
                  style: pw.TextStyle(fontSize: 6.5, color: _muted),
                ),
              ),
            ],
          ],
        ),
        if (total > highlights.length) ...[
          pw.SizedBox(height: 3),
          pw.Text(
            'Showing ${highlights.length} of $total documented photos. '
            'Export the Full Report for the complete gallery.',
            style: pw.TextStyle(fontSize: 6.5, color: _muted),
          ),
        ],
        pw.SizedBox(height: 5),
        _quickPhotoGrid(highlights, data),
        pw.Spacer(),
        _acknowledgment(data),
        pw.SizedBox(height: 6),
        _pageFooter(data, pageNumber: 1, pagesCount: 1),
      ],
    );
  },
);

pw.MultiPage _fullReport(PdfReportData data) => pw.MultiPage(
  pageFormat: PdfPageFormat.a4,
  margin: const pw.EdgeInsets.fromLTRB(30, 30, 30, 22),
  maxPages: 40,
  header: (context) =>
      context.pageNumber == 1 ? pw.SizedBox() : _runningHeader(data),
  footer: (context) => _pageFooter(
    data,
    pageNumber: context.pageNumber,
    pagesCount: context.pagesCount,
  ),
  build: (context) => [
    _companyHeader(data),
    pw.SizedBox(height: 8),
    _rule(),
    pw.SizedBox(height: 9),
    _details(data),
    pw.SizedBox(height: 12),
    _summary(data),
    pw.SizedBox(height: 14),
    ..._stageSections(data),
    pw.SizedBox(height: 6),
    _acknowledgment(data),
  ],
);

// ---------------------------------------------------------------------------
// Header, details, summary
// ---------------------------------------------------------------------------

pw.Widget _companyHeader(PdfReportData data) {
  final business = data.business;
  final logo = _embeddedImage(business.logoPath);
  final contact = [business.phone, business.email]
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .join('  ·  ');
  final license = business.licenseNumber.trim();

  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      if (logo != null) ...[
        pw.Container(
          width: 44,
          height: 44,
          margin: const pw.EdgeInsets.only(right: 10),
          child: pw.Image(logo, fit: pw.BoxFit.contain),
        ),
      ],
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              _businessName(business),
              style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
              maxLines: 1,
              overflow: pw.TextOverflow.clip,
            ),
            if (contact.isNotEmpty) ...[
              pw.SizedBox(height: 2),
              pw.Text(
                contact,
                style: pw.TextStyle(fontSize: 7.5, color: _muted),
                maxLines: 1,
                overflow: pw.TextOverflow.clip,
              ),
            ],
            if (license.isNotEmpty) ...[
              pw.SizedBox(height: 1),
              pw.Text(
                'License $license',
                style: pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
            ],
          ],
        ),
      ),
      pw.SizedBox(width: 12),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(
            data.mode == ReportMode.quick
                ? 'JOB COMPLETION SUMMARY'
                : 'JOB COMPLETION REPORT',
            style: pw.TextStyle(
              fontSize: 6.5,
              fontWeight: pw.FontWeight.bold,
              color: _accent,
              letterSpacing: 1,
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            data.project.reportLabel,
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            'Generated ${DateFormatter.friendlyDateTime(data.generatedAtUtc, DateFormatter.currentOffsetMinutes())}',
            style: pw.TextStyle(fontSize: 6.5, color: _muted),
          ),
        ],
      ),
    ],
  );
}

pw.Widget _runningHeader(PdfReportData data) => pw.Column(
  children: [
    pw.Row(
      children: [
        pw.Text(
          _businessName(data.business),
          style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(width: 10),
        pw.Expanded(
          child: pw.Text(
            '${data.project.reportLabel} · ${data.project.name}',
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(fontSize: 7, color: _muted),
            maxLines: 1,
            overflow: pw.TextOverflow.clip,
          ),
        ),
      ],
    ),
    pw.SizedBox(height: 4),
    _rule(thickness: 0.5),
    pw.SizedBox(height: 8),
  ],
);

pw.Widget _details(PdfReportData data) {
  final project = data.project;
  final workOrder = project.workOrder?.trim();
  final clientPhone = project.clientPhone?.trim();
  final jobDate = _jobDateRange(data.photos);

  return pw.Container(
    padding: const pw.EdgeInsets.all(9),
    decoration: pw.BoxDecoration(
      color: _surface,
      border: pw.Border.all(color: _line, width: 0.5),
      borderRadius: pw.BorderRadius.circular(3),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'JOB',
                    style: pw.TextStyle(
                      fontSize: 6,
                      color: _muted,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 0.7,
                    ),
                  ),
                  pw.SizedBox(height: 1.5),
                  pw.Text(
                    project.name,
                    style: pw.TextStyle(
                      fontSize: 10.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                    maxLines: 2,
                    overflow: pw.TextOverflow.clip,
                  ),
                ],
              ),
            ),
            pw.SizedBox(width: 10),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 2.5,
              ),
              decoration: pw.BoxDecoration(
                color: project.isSigned
                    ? PdfColor.fromInt(0xFFD1FAE5)
                    : PdfColor.fromInt(0xFFFEF3C7),
                borderRadius: pw.BorderRadius.circular(2),
              ),
              child: pw.Text(
                project.isSigned ? 'COMPLETED · SIGNED' : 'ACTIVE · UNSIGNED',
                style: pw.TextStyle(
                  fontSize: 6,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.5,
                  color: project.isSigned ? _success : _accent,
                ),
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Divider(height: 0, thickness: 0.4, color: _line),
        pw.SizedBox(height: 6),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(flex: 3, child: _field('CLIENT', project.clientName)),
            pw.Expanded(
              flex: 4,
              child: _field('SITE ADDRESS', project.address),
            ),
            pw.Expanded(
              flex: 2,
              child: _field(
                'WORK ORDER',
                (workOrder == null || workOrder.isEmpty)
                    ? 'Not provided'
                    : workOrder,
              ),
            ),
          ],
        ),
        if ((clientPhone != null && clientPhone.isNotEmpty) ||
            jobDate != null) ...[
          pw.SizedBox(height: 6),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 3,
                child: _field(
                  'CLIENT PHONE',
                  (clientPhone != null && clientPhone.isNotEmpty)
                      ? clientPhone
                      : 'Not provided',
                ),
              ),
              pw.Expanded(
                flex: 4,
                child: _field('JOB DATE', jobDate ?? 'Not recorded'),
              ),
              pw.Expanded(
                flex: 2,
                child: _field(
                  'PHOTOS',
                  '${data.photos.length} documented',
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

pw.Widget _field(String label, String value) => pw.Column(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: [
    pw.Text(
      label,
      style: pw.TextStyle(
        fontSize: 6,
        color: _muted,
        fontWeight: pw.FontWeight.bold,
        letterSpacing: 0.7,
      ),
    ),
    pw.SizedBox(height: 1.5),
    pw.Text(
      value,
      style: pw.TextStyle(fontSize: 8.5),
      maxLines: 2,
      overflow: pw.TextOverflow.clip,
    ),
  ],
);

pw.Widget _summary(PdfReportData data, {int? maxLines}) {
  final notes = data.project.notes?.trim();
  final empty = notes == null || notes.isEmpty;
  final text = empty ? 'No work summary was entered for this job.' : notes;

  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      _sectionTitle('WORK COMPLETED'),
      pw.SizedBox(height: 4),
      pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 8.5,
          lineSpacing: 1.4,
          color: empty ? _muted : null,
        ),
        maxLines: maxLines,
        overflow: maxLines == null
            ? pw.TextOverflow.visible
            : pw.TextOverflow.clip,
      ),
    ],
  );
}

pw.Widget _sectionTitle(String text) => pw.Column(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: [
    pw.Text(
      text,
      style: pw.TextStyle(
        fontSize: 7.5,
        fontWeight: pw.FontWeight.bold,
        letterSpacing: 1,
      ),
    ),
    pw.SizedBox(height: 3),
    pw.Divider(height: 0, thickness: 1.2, color: _accent),
  ],
);

// ---------------------------------------------------------------------------
// Photo sections
// ---------------------------------------------------------------------------

pw.Widget _quickPhotoGrid(List<PhotoModel> photos, PdfReportData data) {
  if (photos.isEmpty) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: _surface,
        border: pw.Border.all(color: _line, width: 0.5),
        borderRadius: pw.BorderRadius.circular(3),
      ),
      child: pw.Text(
        'No highlight photos were starred for the Quick Report. Star up to '
        '${AppLimits.quickReportMaxPhotos} photos in the job to include them here.',
        style: pw.TextStyle(fontSize: 7.5, color: _muted),
      ),
    );
  }

  final imageHeight = photos.length <= 2 ? 260.0 : 148.0;
  final omittedCount = data.photos.length - photos.length;

  return pw.Column(
    children: _photoRows(
      photos,
      data,
      imageHeight: imageHeight,
      dense: true,
      trailingCard: omittedCount > 0 && photos.length.isOdd
          ? _morePhotosCard(omittedCount, data.photos, imageHeight)
          : null,
    ),
  );
}

pw.Widget _morePhotosCard(
  int omittedCount,
  List<PhotoModel> allPhotos,
  double imageHeight,
) => pw.Container(
  height: imageHeight + 48,
  padding: const pw.EdgeInsets.all(14),
  decoration: pw.BoxDecoration(
    color: _surface,
    border: pw.Border.all(color: _line, width: 0.5),
    borderRadius: pw.BorderRadius.circular(3),
  ),
  child: pw.Center(
    child: pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Text(
          '+$omittedCount more ${omittedCount == 1 ? 'photo' : 'photos'}',
          style: pw.TextStyle(
            fontSize: 11,
            fontWeight: pw.FontWeight.bold,
            color: _accent,
          ),
        ),
        pw.SizedBox(height: 5),
        pw.Text(
          _stageBreakdown(allPhotos),
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Export the Full Report to view every timestamped photo and note.',
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 6.5, color: _muted, lineSpacing: 1.3),
        ),
      ],
    ),
  ),
);

/// Full-report photo sections, in stage order; empty stages print nothing.
List<pw.Widget> _stageSections(PdfReportData data) {
  final widgets = <pw.Widget>[];

  for (final stage in PhotoStage.values) {
    final photos = data.photos.where((photo) => photo.stage == stage).toList()
      ..sort(_chronological);
    if (photos.isEmpty) continue;

    widgets
      ..add(_stageHeader(stage, photos.length))
      ..add(pw.SizedBox(height: 6))
      ..addAll(_photoRows(photos, data, imageHeight: 128))
      ..add(pw.SizedBox(height: 10));
  }

  if (widgets.isEmpty) {
    widgets.add(
      pw.Text(
        'No photos were documented for this job.',
        style: pw.TextStyle(fontSize: 8.5, color: _muted),
      ),
    );
  }
  return widgets;
}

pw.Widget _stageHeader(PhotoStage stage, int count) => pw.Row(
  children: [
    pw.Container(width: 3, height: 12, color: _stageColor(stage)),
    pw.SizedBox(width: 6),
    pw.Text(
      stage.label,
      style: pw.TextStyle(
        fontSize: 8.5,
        fontWeight: pw.FontWeight.bold,
        letterSpacing: 1.1,
      ),
    ),
    pw.SizedBox(width: 6),
    pw.Text(
      count == 1 ? '1 photo' : '$count photos',
      style: pw.TextStyle(fontSize: 7, color: _muted),
    ),
  ],
);

/// Two-column rows. Top-level rows let [pw.MultiPage] break between rows
/// instead of pushing a whole gallery to the next page.
List<pw.Widget> _photoRows(
  List<PhotoModel> photos,
  PdfReportData data, {
  required double imageHeight,
  bool dense = false,
  pw.Widget? trailingCard,
}) {
  final rows = <pw.Widget>[];

  for (var index = 0; index < photos.length; index += 2) {
    final pair = photos.skip(index).take(2).toList(growable: false);
    final isLastRow = index + 2 >= photos.length;

    rows.add(
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (var column = 0; column < 2; column++) ...[
            if (column > 0) pw.SizedBox(width: 8),
            pw.Expanded(
              child: column < pair.length
                  ? _photoCard(
                      pair[column],
                      data,
                      imageHeight: imageHeight,
                      dense: dense,
                    )
                  : (isLastRow && trailingCard != null
                        ? trailingCard
                        : pw.SizedBox()),
            ),
          ],
        ],
      ),
    );

    if (!isLastRow) rows.add(pw.SizedBox(height: 8));
  }

  return rows;
}

pw.Widget _photoCard(
  PhotoModel photo,
  PdfReportData data, {
  required double imageHeight,
  required bool dense,
}) {
  final image = _embeddedImage(photo.stampedPath);
  final address = photo.address?.trim();
  final note = photo.note?.trim();
  final gps = photoGpsLine(photo, showExactGps: data.showExactGps);
  final mapUrl = photoMapUrl(photo, showExactGps: data.showExactGps);
  final missingLocationText = photo.locationStatus == LocationStatus.denied
      ? 'Device location: permission denied'
      : 'Device location: unavailable';

  return pw.Container(
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _line, width: 0.5),
      borderRadius: pw.BorderRadius.circular(3),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          height: imageHeight,
          width: double.infinity,
          alignment: pw.Alignment.center,
          color: _surface,
          child: image == null
              ? pw.Center(
                  child: pw.Text(
                    'Photo file missing',
                    style: pw.TextStyle(fontSize: 6.5, color: _muted),
                  ),
                )
              : pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(6, 4, 6, 5),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1.5,
                    ),
                    decoration: pw.BoxDecoration(
                      color: _stageTint(photo.stage),
                      borderRadius: pw.BorderRadius.circular(2),
                    ),
                    child: pw.Text(
                      photo.stage.label,
                      style: pw.TextStyle(
                        fontSize: 5.5,
                        color: _stageColor(photo.stage),
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  pw.Spacer(),
                  pw.Text(
                    DateFormatter.friendlyDateTime(
                      photo.capturedAt,
                      photo.timezoneOffsetMinutes,
                    ),
                    style: pw.TextStyle(fontSize: 6, color: _muted),
                  ),
                ],
              ),
              if (address != null && address.isNotEmpty) ...[
                pw.SizedBox(height: 2.5),
                pw.Text(
                  address,
                  style: pw.TextStyle(fontSize: 6.5),
                  maxLines: 1,
                  overflow: pw.TextOverflow.clip,
                ),
              ],
              if (note != null && note.isNotEmpty) ...[
                pw.SizedBox(height: 2),
                pw.Text(
                  note,
                  style: pw.TextStyle(fontSize: 7, lineSpacing: 1),
                  maxLines: dense ? 1 : 2,
                  overflow: pw.TextOverflow.clip,
                ),
              ],
              pw.SizedBox(height: 2),
              if (gps == null)
                pw.Text(
                  missingLocationText,
                  style: pw.TextStyle(fontSize: 5.8, color: _muted),
                  maxLines: 1,
                  overflow: pw.TextOverflow.clip,
                )
              else if (mapUrl == null)
                pw.Text(
                  gps,
                  style: pw.TextStyle(fontSize: 6, color: _muted),
                  maxLines: 1,
                  overflow: pw.TextOverflow.clip,
                )
              else
                pw.UrlLink(
                  destination: mapUrl,
                  child: pw.Text(
                    gps,
                    style: pw.TextStyle(
                      fontSize: 6,
                      color: _info,
                      decoration: pw.TextDecoration.underline,
                    ),
                    maxLines: 1,
                    overflow: pw.TextOverflow.clip,
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Client acknowledgment + footer
// ---------------------------------------------------------------------------

pw.Widget _acknowledgment(PdfReportData data) {
  final project = data.project;
  final signedAt = project.signedAt;
  final signature = project.isSigned
      ? _embeddedImage(project.signaturePath)
      : null;
  final role = project.signerRole?.trim();

  return pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.all(9),
    decoration: pw.BoxDecoration(
      color: _surface,
      border: pw.Border.all(color: _line, width: 0.5),
      borderRadius: pw.BorderRadius.circular(3),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'CLIENT ACKNOWLEDGMENT',
          style: pw.TextStyle(
            fontSize: 7.5,
            fontWeight: pw.FontWeight.bold,
            letterSpacing: 1,
          ),
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          'I acknowledge that the work documented in this report was inspected '
          'and completed as described.',
          style: pw.TextStyle(fontSize: 7.5, color: _muted, lineSpacing: 1),
        ),
        pw.SizedBox(height: 7),
        if (project.isSigned)
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Container(
                width: 168,
                height: 46,
                decoration: pw.BoxDecoration(
                  border: signature == null
                      ? pw.Border.all(color: _line, width: 0.5)
                      : pw.Border(
                          bottom: pw.BorderSide(color: _line, width: 0.7),
                        ),
                ),
                padding: const pw.EdgeInsets.only(bottom: 3),
                child: signature == null
                    ? pw.Center(
                        child: pw.Text(
                          'Signature file unavailable',
                          style: pw.TextStyle(fontSize: 6, color: _muted),
                        ),
                      )
                    : pw.Center(
                        child: pw.Image(signature, fit: pw.BoxFit.contain),
                      ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      project.signerName ?? 'Client',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: pw.TextOverflow.clip,
                    ),
                    if (role != null && role.isNotEmpty)
                      pw.Text(
                        role,
                        style: pw.TextStyle(fontSize: 7.5, color: _muted),
                      ),
                    if (signedAt != null)
                      pw.Text(
                        'Signed ${DateFormatter.utcStamp(signedAt)}',
                        style: pw.TextStyle(fontSize: 6.5, color: _muted),
                      ),
                  ],
                ),
              ),
            ],
          )
        else
          pw.Column(
            children: [
              pw.Row(
                children: [
                  pw.Expanded(child: _blankLine('Signature')),
                  pw.SizedBox(width: 18),
                  pw.Expanded(child: _blankLine('Printed name')),
                ],
              ),
              pw.SizedBox(height: 5),
              pw.Text(
                'This job is awaiting the on-screen client acknowledgment.',
                style: pw.TextStyle(fontSize: 6.5, color: _muted),
              ),
            ],
          ),
      ],
    ),
  );
}

pw.Widget _blankLine(String label) => pw.Column(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: [
    pw.SizedBox(height: 14),
    pw.Divider(height: 0, thickness: 0.6, color: _line),
    pw.SizedBox(height: 2),
    pw.Text(label, style: pw.TextStyle(fontSize: 6.5, color: _muted)),
  ],
);

pw.Widget _pageFooter(
  PdfReportData data, {
  required int pageNumber,
  required int pagesCount,
}) {
  final watermark = PdfReportService.watermarkFor(data);

  return pw.Column(
    children: [
      pw.SizedBox(height: 5),
      _rule(thickness: 0.5),
      pw.SizedBox(height: 3),
      pw.Row(
        children: [
          if (watermark != null)
            pw.Text(watermark, style: pw.TextStyle(fontSize: 6, color: _muted)),
          pw.Spacer(),
          pw.Text(
            'Page $pageNumber of $pagesCount',
            style: pw.TextStyle(fontSize: 6, color: _muted),
          ),
        ],
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------

pw.Widget _rule({double thickness = 0.8}) =>
    pw.Divider(height: 0, thickness: thickness, color: _line);

String _businessName(BusinessProfileModel business) {
  final name = business.businessName.trim();
  return name.isEmpty ? 'WorkProof' : name;
}

/// Decodes a local image for the PDF, or null when the file is missing or not
/// an image. A vanished file degrades one card; it never fails the report.
pw.MemoryImage? _embeddedImage(String? path) {
  if (path == null || path.isEmpty) return null;

  try {
    final file = File(path);
    if (!file.existsSync()) return null;
    final bytes = file.readAsBytesSync();
    if (bytes.isEmpty) return null;
    return pw.MemoryImage(Uint8List.fromList(bytes));
  } on FileSystemException {
    return null;
  } on FormatException {
    return null;
  }
}
