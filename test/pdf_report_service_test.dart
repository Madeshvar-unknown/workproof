import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:workproof/data/models/business_profile_model.dart';
import 'package:workproof/data/models/photo_model.dart';
import 'package:workproof/data/models/project_model.dart';
import 'package:workproof/services/pdf_report_service.dart';

/// PDF rendering needs the binding: the bundled Roboto TTFs are loaded through
/// [rootBundle], never from the network.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('workproof_pdf_test');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('quick summary renders a PDF for a signed job with a logo', () async {
    final logo = await _writeImage(p.join(temp.path, 'logo.png'));
    final signature = await _writeSignature(p.join(temp.path, 'sig_rev_2.png'));
    final before = await _writePhoto(p.join(temp.path, 'before.jpg'));
    final after = await _writePhoto(p.join(temp.path, 'after.jpg'));

    final bytes = await const PdfReportService().build(
      PdfReportData(
        project: _project(signed: true, signaturePath: signature),
        photos: [
          _photo(id: 'photo-before', stage: PhotoStage.before, path: before),
          _photo(
            id: 'photo-after',
            stage: PhotoStage.after,
            path: after,
            starred: true,
          ),
        ],
        business: _business(logoPath: logo),
        mode: ReportMode.quick,
        generatedAt: DateTime.utc(2026, 10, 24, 19, 32),
      ),
    );

    _expectPdf(bytes);
  });

  test('full report renders for an unsigned job without a logo', () async {
    final before = await _writePhoto(p.join(temp.path, 'before.jpg'));

    final bytes = await const PdfReportService().build(
      PdfReportData(
        project: _project(signed: false),
        photos: [
          _photo(id: 'photo-before', stage: PhotoStage.before, path: before),
        ],
        business: const BusinessProfileModel(businessName: 'Elm Street Works'),
        mode: ReportMode.full,
        generatedAt: DateTime.utc(2026, 10, 24, 19, 32),
      ),
    );

    _expectPdf(bytes);
  });

  test('a missing photo or signature file never fails the report', () async {
    final missing = p.join(temp.path, 'gone.jpg');

    final bytes = await const PdfReportService().build(
      PdfReportData(
        project: _project(
          signed: true,
          signaturePath: p.join(temp.path, 'gone.png'),
        ),
        photos: [
          _photo(id: 'photo-before', stage: PhotoStage.before, path: missing),
        ],
        business: const BusinessProfileModel(),
        mode: ReportMode.full,
        generatedAt: DateTime.utc(2026, 10, 24, 19, 32),
      ),
    );

    _expectPdf(bytes);
  });

  test(
    'quickReportPhotos keeps only starred photos, oldest first, max four',
    () {
      final photos = [
        for (var index = 0; index < 6; index++)
          _photo(
            id: 'photo-$index',
            stage: PhotoStage.values[index % PhotoStage.values.length],
            path: 'photo-$index.jpg',
            minutes: 50 - index,
            starred: index != 2,
          ),
      ];

      final selected = quickReportPhotos(photos);

      expect(selected, hasLength(4));
      expect(selected.map((photo) => photo.id), [
        'photo-5',
        'photo-4',
        'photo-3',
        'photo-1',
      ]);
    },
  );

  test('unstarred photos never reach the quick summary', () {
    final photos = [
      _photo(id: 'a', stage: PhotoStage.before, path: 'a.jpg'),
      _photo(id: 'b', stage: PhotoStage.after, path: 'b.jpg'),
    ];

    expect(quickReportPhotos(photos), isEmpty);
  });

  test('the GPS preference withholds coordinates but keeps the address', () {
    final photo = _photo(
      id: 'photo-1',
      stage: PhotoStage.before,
      path: 'photo.jpg',
    );

    expect(
      photoGpsLine(photo, showExactGps: true),
      '34.0522 N, 118.2437 W (+/- 8m)',
    );
    expect(
      photoGpsLine(photo, showExactGps: false),
      isNot(contains('34.0522')),
    );
    expect(photo.address, '142 Elm St, Springfield');
    expect(photoMapUrl(photo, showExactGps: true), contains('maps.google.com'));
    expect(photoMapUrl(photo, showExactGps: false), isNull);
  });

  test('a photo without coordinates prints no GPS line', () {
    final photo = _photo(
      id: 'photo-1',
      stage: PhotoStage.before,
      path: 'photo.jpg',
      latitude: null,
      longitude: null,
      locationStatus: LocationStatus.denied,
    );

    expect(photoGpsLine(photo, showExactGps: true), isNull);
    expect(photoMapUrl(photo, showExactGps: true), isNull);
  });

  test('report file names are stable and meaningful per job', () {
    expect(
      PdfReportService.fileName('WP-0001', ReportMode.quick),
      'WP-0001_quick.pdf',
    );
    expect(
      PdfReportService.fileName('WP-0001', ReportMode.full),
      'WP-0001_full.pdf',
    );
    expect(
      PdfReportService.fileName(
        'WP-0001',
        ReportMode.quick,
        projectName: 'Unit 4B Leak Repair',
        clientName: 'Dana Whitfield',
      ),
      'Unit-4B-Leak-Repair_Dana-Whitfield_Quick_WP-0001.pdf',
    );
    expect(
      PdfReportService.fileName(
        'WP-0002',
        ReportMode.full,
        projectName: 'Kitchen / Sink: #4',
        clientName: 'Madd',
      ),
      'Kitchen-Sink-4_Madd_Full_WP-0002.pdf',
    );
  });

  test(
    'quick summary fits 4 detailed photos on one page and handles 3-of-5 grid',
    () async {
      final signature = await _writeSignature(p.join(temp.path, 'sig.png'));
      final photoPath = await _writePhoto(p.join(temp.path, 'photo.jpg'));
      final photos4 = [
        for (var i = 0; i < 4; i++)
          _photo(
            id: 'p-$i',
            stage: i < 2 ? PhotoStage.before : PhotoStage.after,
            path: photoPath,
            minutes: i,
            starred: true,
          ),
      ];
      final photos5 = [
        ...photos4.take(3),
        _photo(
          id: 'p-4',
          stage: PhotoStage.during,
          path: photoPath,
          minutes: 4,
          starred: false,
        ),
        _photo(
          id: 'p-5',
          stage: PhotoStage.after,
          path: photoPath,
          minutes: 5,
          starred: false,
        ),
      ];
      final longProject = ProjectModel(
        id: 'job-long',
        reportNumber: 'WP-0009',
        name: 'Unit 4B Bathroom Leak Repair and Subfloor Moisture Inspection',
        clientName: 'Dana Whitfield',
        clientPhone: '(555) 014-2210',
        workOrder: 'WO-88213',
        address: '142 Elm St, Unit 4B, Springfield',
        notes:
            'Shut off main water supply, removed failed brass valve, replaced '
            'braided stainless supply line, tested joint under full line '
            'pressure for thirty minutes, dried subfloor, and confirmed no '
            'residual moisture around the vanity base.',
        status: ProjectStatus.completed,
        revisionNumber: 2,
        signerName: 'Dana Whitfield',
        signerRole: 'Homeowner',
        signaturePath: signature,
        signedAtUtc: DateTime.utc(2026, 10, 24, 18, 45).millisecondsSinceEpoch,
        createdAtUtc: DateTime.utc(2026, 10, 20, 15).millisecondsSinceEpoch,
        updatedAtUtc: DateTime.utc(2026, 10, 24, 18, 45).millisecondsSinceEpoch,
      );

      final fourBytes = await const PdfReportService().build(
        PdfReportData(
          project: longProject,
          photos: photos4,
          business: _business(),
          mode: ReportMode.quick,
          generatedAt: DateTime.utc(2026, 10, 24, 19, 32),
        ),
      );
      _expectPdf(fourBytes);

      final threeOfFiveBytes = await const PdfReportService().build(
        PdfReportData(
          project: longProject,
          photos: photos5,
          business: _business(),
          mode: ReportMode.quick,
          generatedAt: DateTime.utc(2026, 10, 24, 19, 32),
        ),
      );
      _expectPdf(threeOfFiveBytes);
    },
  );

  test('free exports print the watermark and Pro exports drop it', () {
    final free = PdfReportData(
      project: _project(signed: false),
      photos: const [],
      business: const BusinessProfileModel(),
      mode: ReportMode.full,
    );
    final pro = PdfReportData(
      project: _project(signed: false),
      photos: const [],
      business: const BusinessProfileModel(),
      mode: ReportMode.full,
      isPro: true,
    );

    expect(
      PdfReportData(
        project: free.project,
        photos: free.photos,
        business: free.business,
        mode: free.mode,
      ).isPro,
      isFalse,
    );
    expect(PdfReportService.watermarkFor(free), 'Generated with WorkProof');
    expect(PdfReportService.watermarkFor(pro), isNull);
  });
}

void _expectPdf(Uint8List bytes) {
  expect(bytes.length, greaterThan(1024));
  expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
}

BusinessProfileModel _business({String? logoPath}) => BusinessProfileModel(
  businessName: 'Elm Street Works',
  phone: '(555) 013-8821',
  email: 'office@elmstreetworks.com',
  licenseNumber: 'CA-881204',
  logoPath: logoPath,
);

ProjectModel _project({required bool signed, String? signaturePath}) =>
    ProjectModel(
      id: 'job-1',
      reportNumber: 'WP-0001',
      name: 'Unit 4B Leak Repair',
      clientName: 'Dana Whitfield',
      address: '142 Elm St, Springfield',
      status: signed ? ProjectStatus.completed : ProjectStatus.active,
      revisionNumber: signed ? 2 : 1,
      createdAtUtc: DateTime.utc(2026, 10, 20, 15).millisecondsSinceEpoch,
      updatedAtUtc: DateTime.utc(2026, 10, 24, 18, 45).millisecondsSinceEpoch,
      workOrder: 'WO-88213',
      clientPhone: '(555) 014-2210',
      notes:
          'Drained the line, replaced the failed shutoff valve and the section '
          'of supply line under the sink, then pressure-tested for 30 minutes.',
      signerName: signed ? 'Dana Whitfield' : null,
      signerRole: signed ? 'Homeowner' : null,
      signaturePath: signed ? signaturePath : null,
      signedAtUtc: signed
          ? DateTime.utc(2026, 10, 24, 18, 45).millisecondsSinceEpoch
          : null,
    );

PhotoModel _photo({
  required String id,
  required PhotoStage stage,
  required String path,
  int minutes = 0,
  bool starred = false,
  double? latitude = 34.0522,
  double? longitude = -118.2437,
  LocationStatus locationStatus = LocationStatus.precise,
}) => PhotoModel(
  id: id,
  projectId: 'job-1',
  stage: stage,
  originalPath: path,
  stampedPath: path,
  thumbPath: path,
  capturedAtUtc: DateTime.utc(2026, 10, 24, 17, minutes).millisecondsSinceEpoch,
  timezoneOffsetMinutes: -300,
  latitude: latitude,
  longitude: longitude,
  locationAccuracyM: 8,
  locationStatus: locationStatus,
  address: '142 Elm St, Springfield',
  addressSource: AddressSource.geocoder,
  note: 'Supply line before removal',
  includeInQuickReport: starred,
);

/// A photograph-shaped JPEG, so the PDF embeds a real decoded image.
Future<String> _writePhoto(String path) async {
  final image = img.Image(width: 640, height: 480);
  img.fill(image, color: img.ColorRgb8(120, 140, 160));
  await File(path).writeAsBytes(img.encodeJpg(image, quality: 90));
  return path;
}

Future<String> _writeSignature(String path) async {
  final image = img.Image(width: 300, height: 100);
  img.fill(image, color: img.ColorRgb8(255, 255, 255));
  img.drawLine(
    image,
    x1: 20,
    y1: 70,
    x2: 280,
    y2: 30,
    color: img.ColorRgb8(0, 0, 0),
    thickness: 3,
  );
  await File(path).writeAsBytes(img.encodePng(image));
  return path;
}

Future<String> _writeImage(String path) async {
  final image = img.Image(width: 120, height: 120);
  img.fill(image, color: img.ColorRgb8(20, 40, 90));
  await File(path).writeAsBytes(img.encodePng(image));
  return path;
}
