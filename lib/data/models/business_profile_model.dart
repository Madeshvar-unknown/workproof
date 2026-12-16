/// Branding + PDF preferences, persisted in the `settings` key/value table.
///
/// Stored under the `business.*` key namespace so settings never collide with
/// counters (e.g. the report-number sequence) kept in the same table.
class BusinessProfileModel {
  const BusinessProfileModel({
    this.businessName = '',
    this.phone = '',
    this.email = '',
    this.licenseNumber = '',
    this.logoPath,
    this.includeGpsOnPdf = true,
  });

  static const BusinessProfileModel empty = BusinessProfileModel();

  static const String keyBusinessName = 'business.name';
  static const String keyPhone = 'business.phone';
  static const String keyEmail = 'business.email';
  static const String keyLicenseNumber = 'business.license_number';
  static const String keyLogoPath = 'business.logo_path';
  static const String keyIncludeGpsOnPdf = 'business.include_gps_on_pdf';

  final String businessName;
  final String phone;
  final String email;
  final String licenseNumber;

  /// Absolute path of `branding/business_logo.png`, when one has been picked.
  final String? logoPath;

  /// Default for the PDF screen's "Show Exact GPS Coordinates" toggle.
  final bool includeGpsOnPdf;

  /// A name is the minimum needed for a report header to look intentional.
  bool get isConfigured => businessName.trim().isNotEmpty;

  factory BusinessProfileModel.fromSettings(Map<String, String> values) =>
      BusinessProfileModel(
        businessName: values[keyBusinessName] ?? '',
        phone: values[keyPhone] ?? '',
        email: values[keyEmail] ?? '',
        licenseNumber: values[keyLicenseNumber] ?? '',
        logoPath: values[keyLogoPath],
        includeGpsOnPdf: values[keyIncludeGpsOnPdf] != '0',
      );

  Map<String, String> toSettings() => {
    keyBusinessName: businessName.trim(),
    keyPhone: phone.trim(),
    keyEmail: email.trim(),
    keyLicenseNumber: licenseNumber.trim(),
    if (logoPath != null && logoPath!.isNotEmpty) keyLogoPath: logoPath!,
    keyIncludeGpsOnPdf: includeGpsOnPdf ? '1' : '0',
  };

  BusinessProfileModel copyWith({
    String? businessName,
    String? phone,
    String? email,
    String? licenseNumber,
    String? logoPath,
    bool? includeGpsOnPdf,
  }) => BusinessProfileModel(
    businessName: businessName ?? this.businessName,
    phone: phone ?? this.phone,
    email: email ?? this.email,
    licenseNumber: licenseNumber ?? this.licenseNumber,
    logoPath: logoPath ?? this.logoPath,
    includeGpsOnPdf: includeGpsOnPdf ?? this.includeGpsOnPdf,
  );

  /// The same profile with no logo. [copyWith] cannot express this because a
  /// null argument means "keep the current logo", not "remove it".
  BusinessProfileModel withoutLogo() => BusinessProfileModel(
    businessName: businessName,
    phone: phone,
    email: email,
    licenseNumber: licenseNumber,
    includeGpsOnPdf: includeGpsOnPdf,
  );
}
