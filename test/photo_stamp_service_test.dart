import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:workproof/data/models/photo_model.dart';
import 'package:workproof/services/photo_stamp_service.dart';

/// Plain white capture, so the dark banner is unambiguous when sampled.
Uint8List _captureBytes({int width = 400, int height = 300}) {
  final image = img.Image(width: width, height: height)
    ..clear(img.ColorRgb8(255, 255, 255));
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

StampRequest _request(
  Directory directory, {
  double? latitude = 34.0522,
  double? longitude = -118.2437,
  double? accuracyM = 8,
  LocationStatus status = LocationStatus.precise,
  String? address = '142 Elm St, Springfield',
  AddressSource addressSource = AddressSource.geocoder,
  String projectName = 'Unit 4B Leak Repair',
}) => StampRequest(
  photoId: 'photo-1',
  projectId: 'job-1',
  projectName: projectName,
  stage: PhotoStage.before,
  jobAddress: '1 Site Road',
  capturedAtUtc: DateTime.utc(2026, 10, 24, 19, 32).millisecondsSinceEpoch,
  timezoneOffsetMinutes: -300,
  imageBytes: _captureBytes(),
  originalPath: p.join(directory.path, 'photo-1_orig.jpg'),
  stampedPath: p.join(directory.path, 'photo-1_stamped.jpg'),
  thumbPath: p.join(directory.path, 'photo-1_thumb.jpg'),
  address: address,
  addressSource: addressSource,
  locationStatus: status,
  latitude: latitude,
  longitude: longitude,
  accuracyM: accuracyM,
);

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('workproof_stamp_');
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  group('PhotoStampService.process', () {
    test('writes original, stamped copy and a 300px thumbnail', () async {
      final request = _request(directory);

      final output = await const PhotoStampService().process(request);

      expect(output.width, 400);
      expect(output.height, 300);
      for (final path in [
        output.originalPath,
        output.stampedPath,
        output.thumbPath,
      ]) {
        expect(File(path).existsSync(), isTrue, reason: path);
      }

      final stamped = img.decodeImage(
        File(output.stampedPath).readAsBytesSync(),
      );
      final thumb = img.decodeImage(File(output.thumbPath).readAsBytesSync());
      expect(stamped, isNotNull);
      expect(thumb, isNotNull);
      expect(thumb!.width, 300);
    });

    test('burns a dark banner across the bottom of the stamped copy only', () async {
      final request = _request(directory);
      final output = await const PhotoStampService().process(request);

      final stamped = img.decodeImage(
        File(output.stampedPath).readAsBytesSync(),
      )!;
      final original = img.decodeImage(
        File(output.originalPath).readAsBytesSync(),
      )!;

      // The banner is 11% of the height, so the last 5% is inside it while the
      // middle of the photo is untouched.
      final bannerPixel = stamped.getPixel(5, stamped.height - 5);
      final originalPixel = original.getPixel(5, original.height - 5);
      final middlePixel = stamped.getPixel(200, 150);

      expect(bannerPixel.r, lessThan(60));
      expect(bannerPixel.g, lessThan(60));
      expect(originalPixel.r, greaterThan(200));
      expect(middlePixel.r, greaterThan(200));
    });
  });

  group('stampLines', () {
    test('prints timestamp, job, geocoded address and coordinates', () {
      final lines = stampLines(_request(directory));

      expect(
        lines[0],
        '2026-10-24 14:32 (UTC-05:00) | Job: Unit 4B Leak Repair',
      );
      expect(lines[1], 'Address: 142 Elm St, Springfield (Geocoded)');
      expect(lines[2], 'GPS: 34.0522 N, 118.2437 W (+/- 8m)');
    });

    test('labels the job address when reverse geocoding fell back to it', () {
      final lines = stampLines(
        _request(
          directory,
          address: '1 Site Road',
          addressSource: AddressSource.projectFallback,
        ),
      );

      expect(lines[1], 'Address: 1 Site Road (Project Address)');
    });

    test('explains an indoor capture without coordinates', () {
      final lines = stampLines(
        _request(
          directory,
          latitude: null,
          longitude: null,
          accuracyM: null,
          status: LocationStatus.unavailable,
        ),
      );

      expect(lines[2], 'GPS: Unavailable - Indoor/Offline');
    });

    test('explains a denied permission differently from an indoor capture', () {
      final lines = stampLines(
        _request(
          directory,
          latitude: null,
          longitude: null,
          accuracyM: null,
          status: LocationStatus.denied,
        ),
      );

      expect(lines[2], 'GPS: Unavailable - Permission Denied');
    });

    test('southern and western coordinates keep their hemisphere', () {
      final lines = stampLines(
        _request(directory, latitude: -33.8688, longitude: -70.6693),
      );

      expect(lines[2], 'GPS: 33.8688 S, 70.6693 W (+/- 8m)');
    });

    test('drops non-ASCII characters before they reach the bitmap font', () {
      final lines = stampLines(
        _request(directory, projectName: 'Café Léak 🚰', address: 'Rue Été'),
      );

      expect(lines[0], contains('Job: Cafe Leak'));
      expect(lines[1], contains('Rue Ete'));
      for (final line in lines) {
        expect(
          line.codeUnits.any((unit) => unit < 0x20 || unit > 0x7E),
          isFalse,
          reason: line,
        );
      }
    });
  });
}
