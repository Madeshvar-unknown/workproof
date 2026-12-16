/// Which phase of the job a photo documents. Stored as `before`/`during`/`after`.
enum PhotoStage {
  before('before', 'BEFORE'),
  during('during', 'DURING'),
  after('after', 'AFTER');

  const PhotoStage(this.dbValue, this.label);

  final String dbValue;

  /// Uppercase badge label used in the grid and the PDF.
  final String label;

  static PhotoStage fromDb(String? value) => values.firstWhere(
    (stage) => stage.dbValue == value,
    orElse: () => PhotoStage.before,
  );
}

/// Result of the best-effort location lookup. A photo is never blocked on GPS:
/// a denied permission or an indoor fix both still produce a saved photo.
enum LocationStatus {
  precise('precise'),
  approximate('approximate'),
  unavailable('unavailable'),
  denied('denied');

  const LocationStatus(this.dbValue);

  final String dbValue;

  bool get hasCoordinates =>
      this == LocationStatus.precise || this == LocationStatus.approximate;

  static LocationStatus fromDb(String? value) => values.firstWhere(
    (status) => status.dbValue == value,
    orElse: () => LocationStatus.unavailable,
  );
}

/// Where the printed address came from.
enum AddressSource {
  geocoder('geocoder'),

  /// Reverse-geocoding failed or was offline; the project's manual address is used.
  projectFallback('project_fallback'),
  none('none');

  const AddressSource(this.dbValue);

  final String dbValue;

  static AddressSource fromDb(String? value) => values.firstWhere(
    (source) => source.dbValue == value,
    orElse: () => AddressSource.none,
  );
}

/// One stamped job photo plus the metadata burned into its bottom banner.
class PhotoModel {
  const PhotoModel({
    required this.id,
    required this.projectId,
    required this.stage,
    required this.originalPath,
    required this.stampedPath,
    required this.thumbPath,
    required this.capturedAtUtc,
    required this.timezoneOffsetMinutes,
    this.latitude,
    this.longitude,
    this.locationAccuracyM,
    this.locationStatus = LocationStatus.unavailable,
    this.address,
    this.addressSource = AddressSource.none,
    this.note,
    this.includeInQuickReport = false,
  });

  final String id;
  final String projectId;
  final PhotoStage stage;

  /// Unmodified capture (EXIF-rotated), e.g. `originals/<id>_orig.jpg`.
  final String originalPath;

  /// Capture with the burned-in metadata bar.
  final String stampedPath;

  /// 300px thumbnail used by the workspace grid.
  final String thumbPath;

  final int capturedAtUtc;
  final int timezoneOffsetMinutes;

  final double? latitude;
  final double? longitude;
  final double? locationAccuracyM;
  final LocationStatus locationStatus;

  /// Resolved street address, or the project's fallback address.
  final String? address;
  final AddressSource addressSource;

  final String? note;

  /// Starred into the 1-page Quick Report (max 4 per project).
  final bool includeInQuickReport;

  DateTime get capturedAt =>
      DateTime.fromMillisecondsSinceEpoch(capturedAtUtc, isUtc: true);

  bool get hasCoordinates =>
      locationStatus.hasCoordinates && latitude != null && longitude != null;

  factory PhotoModel.fromMap(Map<String, Object?> map) => PhotoModel(
    id: map['id'] as String,
    projectId: map['project_id'] as String,
    stage: PhotoStage.fromDb(map['stage'] as String?),
    originalPath: map['original_path'] as String,
    stampedPath: map['stamped_path'] as String,
    thumbPath: map['thumb_path'] as String,
    capturedAtUtc: (map['captured_at_utc'] as num).toInt(),
    timezoneOffsetMinutes: (map['timezone_offset_minutes'] as num).toInt(),
    latitude: (map['latitude'] as num?)?.toDouble(),
    longitude: (map['longitude'] as num?)?.toDouble(),
    locationAccuracyM: (map['location_accuracy_m'] as num?)?.toDouble(),
    locationStatus: LocationStatus.fromDb(map['location_status'] as String?),
    address: map['address'] as String?,
    addressSource: AddressSource.fromDb(map['address_source'] as String?),
    note: map['note'] as String?,
    includeInQuickReport:
        ((map['include_in_quick_report'] as num?)?.toInt() ?? 0) == 1,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'project_id': projectId,
    'stage': stage.dbValue,
    'original_path': originalPath,
    'stamped_path': stampedPath,
    'thumb_path': thumbPath,
    'captured_at_utc': capturedAtUtc,
    'timezone_offset_minutes': timezoneOffsetMinutes,
    'latitude': latitude,
    'longitude': longitude,
    'location_accuracy_m': locationAccuracyM,
    'location_status': locationStatus.dbValue,
    'address': address,
    'address_source': addressSource.dbValue,
    'note': note,
    'include_in_quick_report': includeInQuickReport ? 1 : 0,
  };

  PhotoModel copyWith({String? note, bool? includeInQuickReport}) => PhotoModel(
    id: id,
    projectId: projectId,
    stage: stage,
    originalPath: originalPath,
    stampedPath: stampedPath,
    thumbPath: thumbPath,
    capturedAtUtc: capturedAtUtc,
    timezoneOffsetMinutes: timezoneOffsetMinutes,
    latitude: latitude,
    longitude: longitude,
    locationAccuracyM: locationAccuracyM,
    locationStatus: locationStatus,
    address: address,
    addressSource: addressSource,
    note: note ?? this.note,
    includeInQuickReport: includeInQuickReport ?? this.includeInQuickReport,
  );
}
