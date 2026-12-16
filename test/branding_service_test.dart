import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:workproof/data/models/business_profile_model.dart';
import 'package:workproof/data/repositories/settings_repository.dart';
import 'package:workproof/services/branding_service.dart';
import 'package:workproof/ui/settings/settings_screen.dart';

/// A real PNG, so the decode path is exercised rather than a known-good fake.
Uint8List _png({int width = 1, int height = 1}) =>
    Uint8List.fromList(img.encodePng(img.Image(width: width, height: height)));

/// Loads [file] into the image cache and waits for the decode. Real file I/O
/// needs [WidgetTester.runAsync]; `pump` alone never completes it.
Future<void> _primeCache(WidgetTester tester, File file) async {
  await tester.runAsync(() async {
    final completer = Completer<void>();
    final stream = FileImage(file).resolve(ImageConfiguration.empty);
    stream.addListener(
      ImageStreamListener(
        (_, _) => completer.complete(),
        onError: (error, stack) => completer.completeError(error),
      ),
    );
    await completer.future;
  });
}

void main() {
  // The cache lives on the binding, so eviction needs one even outside
  // `testWidgets`.
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late String logoPath;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('workproof_branding');
    logoPath = p.join(temp.path, 'branding', 'business_logo.png');
  });

  tearDown(() async {
    try {
      if (await temp.exists()) await temp.delete(recursive: true);
    } on FileSystemException {
      // Windows can still hold the decoded logo handle for a frame; the OS
      // temp directory reclaims it.
    }
  });

  test('the image key changes when the logo is overwritten', () async {
    final file = File(logoPath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(_png(width: 1, height: 1));
    final before = BrandingService.imageKey(logoPath);

    // Different bytes and a newer stamp: exactly what picking a new logo does.
    await file.writeAsBytes(_png(width: 4, height: 4));
    file.setLastModifiedSync(DateTime(2026, 1, 2, 3, 4, 5));
    final after = BrandingService.imageKey(logoPath);

    expect(after, isNot(before));
    expect(after, contains(logoPath));
  });

  test('the image key degrades to the path when the file is gone', () {
    expect(BrandingService.imageKey(logoPath), logoPath);
  });

  test('a removed logo stays removed when the settings are reloaded', () {
    final stored = <String, String>{
      ...const BusinessProfileModel(
        businessName: 'Elm Handyman',
        phone: '555-0100',
        logoPath: '/branding/business_logo.png',
      ).toSettings(),
    };
    expect(BusinessProfileModel.fromSettings(stored).logoPath, isNotNull);

    // Mirrors the transaction in SettingsRepository.saveBusinessProfile: a null
    // value deletes the key instead of storing one.
    void apply(BusinessProfileModel profile) {
      SettingsRepository.profileWrites(profile).forEach((key, value) {
        if (value == null) {
          stored.remove(key);
        } else {
          stored[key] = value;
        }
      });
    }

    apply(BusinessProfileModel.fromSettings(stored).withoutLogo());

    expect(stored, isNot(contains(BusinessProfileModel.keyLogoPath)));
    final reloaded = BusinessProfileModel.fromSettings(stored);
    expect(reloaded.logoPath, isNull);
    // The rest of the profile is untouched by the removal.
    expect(reloaded.businessName, 'Elm Handyman');
    expect(reloaded.phone, '555-0100');
  });

  testWidgets('the preview re-keys when the logo file is replaced', (
    tester,
  ) async {
    final file = File(logoPath);
    await tester.runAsync(() async {
      await file.parent.create(recursive: true);
      await file.writeAsBytes(_png(width: 2, height: 2));
      file.setLastModifiedSync(DateTime(2026, 1, 2, 3, 4, 5));
    });

    await tester.pumpWidget(
      MaterialApp(home: CompanyLogoPreview(path: logoPath)),
    );
    final before = tester.widget<Image>(find.byType(Image)).key;
    // The widget keys on the exact bytes currently on disk.
    expect(before, ValueKey(BrandingService.imageKey(logoPath)));

    await tester.runAsync(() async {
      await file.writeAsBytes(_png(width: 6, height: 6));
      file.setLastModifiedSync(DateTime(2026, 2, 3, 4, 5, 6));
    });

    await tester.pumpWidget(
      MaterialApp(home: CompanyLogoPreview(path: logoPath)),
    );
    final after = tester.widget<Image>(find.byType(Image)).key;

    expect(after, ValueKey(BrandingService.imageKey(logoPath)));
    expect(after, isNot(before));
  });

  testWidgets('deleting the logo removes the file and its cached bitmap', (
    tester,
  ) async {
    final file = File(logoPath);
    final legacy = p.join(temp.path, 'old_logo.png');
    await tester.runAsync(() async {
      await file.parent.create(recursive: true);
      await file.writeAsBytes(_png(width: 2, height: 2));
      await File(legacy).writeAsBytes(_png(width: 2, height: 2));
    });
    await _primeCache(tester, file);
    expect(
      PaintingBinding.instance.imageCache.containsKey(FileImage(file)),
      isTrue,
    );

    final service = BrandingService(logoPathResolver: () async => logoPath);
    await tester.runAsync(() => service.deleteLogo(legacy));

    expect(file.existsSync(), isFalse);
    expect(File(legacy).existsSync(), isFalse);
    // Evicted, so a later preview cannot resolve the deleted file from memory.
    expect(
      PaintingBinding.instance.imageCache.containsKey(FileImage(file)),
      isFalse,
    );
  });
}
