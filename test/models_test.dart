import 'package:flutter_test/flutter_test.dart';
import 'package:workproof/data/models/business_profile_model.dart';
import 'package:workproof/data/models/photo_model.dart';
import 'package:workproof/data/models/project_model.dart';

void main() {
  test('a project survives a database round-trip', () {
    final project = ProjectModel(
      id: 'p1',
      reportNumber: 'WP-0001',
      name: 'Unit 4B leak repair',
      clientName: 'Dana Whitfield',
      address: '142 Elm St, Unit 4B',
      status: ProjectStatus.completed,
      revisionNumber: 2,
      createdAtUtc: 1000,
      updatedAtUtc: 2000,
      workOrder: 'WO-9',
      notes: 'Patched and repainted.',
      signerName: 'Dana Whitfield',
      signerRole: 'Homeowner',
      signaturePath: '/jobs/p1/signature/sig_rev_2.png',
      signedAtUtc: 3000,
    );

    final restored = ProjectModel.fromMap(project.toMap());

    expect(restored.toMap(), project.toMap());
    expect(restored.isSigned, isTrue);
    expect(restored.reportLabel, 'WP-0001 · Rev 2');
    expect(restored.signedAt, DateTime.utc(1970, 1, 1, 0, 0, 3));
  });

  test('an unknown status degrades to active', () {
    final project = ProjectModel.fromMap({
      'id': 'p1',
      'report_number': 'WP-0002',
      'name': 'Job',
      'client_name': 'Client',
      'address': 'Street',
      'status': 'something-else',
      'revision_number': 1,
      'created_at_utc': 1,
      'updated_at_utc': 2,
    });

    expect(project.status, ProjectStatus.active);
    expect(project.isSigned, isFalse);
  });

  test('a photo keeps a missing GPS fix nullable', () {
    final photo = PhotoModel(
      id: 'ph1',
      projectId: 'p1',
      stage: PhotoStage.after,
      originalPath: '/jobs/p1/originals/ph1_orig.jpg',
      stampedPath: '/jobs/p1/stamped/ph1_stamped.jpg',
      thumbPath: '/jobs/p1/thumbs/ph1_thumb.jpg',
      capturedAtUtc: 10,
      timezoneOffsetMinutes: -300,
      locationStatus: LocationStatus.unavailable,
      address: '142 Elm St, Unit 4B',
      addressSource: AddressSource.projectFallback,
      note: 'Final coat',
      includeInQuickReport: true,
    );

    final restored = PhotoModel.fromMap(photo.toMap());

    expect(restored.toMap(), photo.toMap());
    expect(restored.hasCoordinates, isFalse);
    expect(restored.stage, PhotoStage.after);
    expect(restored.includeInQuickReport, isTrue);
  });

  test('a business profile round-trips through settings keys', () {
    const profile = BusinessProfileModel(
      businessName: 'Elm Handyman',
      phone: '555-0100',
      email: 'hello@elm.example',
      licenseNumber: 'LIC-42',
      logoPath: '/branding/business_logo.png',
      includeGpsOnPdf: false,
    );

    final restored = BusinessProfileModel.fromSettings(profile.toSettings());

    expect(restored.businessName, 'Elm Handyman');
    expect(restored.includeGpsOnPdf, isFalse);
    expect(restored.logoPath, '/branding/business_logo.png');
    expect(restored.isConfigured, isTrue);
    expect(
      const BusinessProfileModel().toSettings(),
      isNot(contains(BusinessProfileModel.keyLogoPath)),
    );
  });

  test('withoutLogo clears the path that copyWith cannot', () {
    const withLogo = BusinessProfileModel(
      businessName: 'Elm Handyman',
      logoPath: '/branding/business_logo.png',
    );

    // A null argument means "keep", so copyWith can never remove the logo.
    expect(withLogo.copyWith(phone: '555-0100').logoPath, withLogo.logoPath);

    final cleared = withLogo.withoutLogo();
    expect(cleared.logoPath, isNull);
    expect(cleared.businessName, 'Elm Handyman');
    expect(
      cleared.toSettings(),
      isNot(contains(BusinessProfileModel.keyLogoPath)),
    );
  });
}
