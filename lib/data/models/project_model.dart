/// A job's lifecycle: `active` while work is being documented, `completed`
/// once the client has acknowledged it on-screen.
enum ProjectStatus {
  active('active'),
  completed('completed');

  const ProjectStatus(this.dbValue);

  final String dbValue;

  static ProjectStatus fromDb(String? value) => value == completed.dbValue
      ? ProjectStatus.completed
      : ProjectStatus.active;
}

/// One job: the unit a contractor documents, signs and exports as a PDF.
///
/// Timestamps are UTC milliseconds since epoch; `revisionNumber` is bumped every
/// time a client acknowledgment is revoked by a later edit.
class ProjectModel {
  const ProjectModel({
    required this.id,
    required this.reportNumber,
    required this.name,
    required this.clientName,
    required this.address,
    required this.status,
    required this.revisionNumber,
    required this.createdAtUtc,
    required this.updatedAtUtc,
    this.photoCount = 0,
    this.workOrder,
    this.clientPhone,
    this.notes,
    this.signerName,
    this.signerRole,
    this.signaturePath,
    this.signedAtUtc,
  });

  final String id;

  /// Human-facing sequence, e.g. `WP-0001`.
  final String reportNumber;
  final String name;
  final String clientName;
  final String address;
  final ProjectStatus status;
  final int revisionNumber;
  final int createdAtUtc;
  final int updatedAtUtc;

  /// Photos stored for this job. A list projection: it is counted by the
  /// dashboard query rather than stored on the row.
  final int photoCount;

  /// Optional work order / invoice reference.
  final String? workOrder;
  final String? clientPhone;

  /// Summary of work completed, printed in the PDF.
  final String? notes;

  final String? signerName;

  /// e.g. `Homeowner`, `Property Manager`, `Tenant`.
  final String? signerRole;
  final String? signaturePath;
  final int? signedAtUtc;

  bool get isSigned => status == ProjectStatus.completed;

  /// `WP-0001 · Rev 1`
  String get reportLabel => '$reportNumber · Rev $revisionNumber';

  DateTime get createdAt =>
      DateTime.fromMillisecondsSinceEpoch(createdAtUtc, isUtc: true);

  DateTime get updatedAt =>
      DateTime.fromMillisecondsSinceEpoch(updatedAtUtc, isUtc: true);

  DateTime? get signedAt => signedAtUtc == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(signedAtUtc!, isUtc: true);

  factory ProjectModel.fromMap(Map<String, Object?> map) => ProjectModel(
    id: map['id'] as String,
    reportNumber: map['report_number'] as String,
    name: map['name'] as String,
    clientName: map['client_name'] as String,
    address: map['address'] as String,
    status: ProjectStatus.fromDb(map['status'] as String?),
    revisionNumber: (map['revision_number'] as num?)?.toInt() ?? 1,
    createdAtUtc: (map['created_at_utc'] as num).toInt(),
    updatedAtUtc: (map['updated_at_utc'] as num).toInt(),
    photoCount: (map['photo_count'] as num?)?.toInt() ?? 0,
    workOrder: map['work_order'] as String?,
    clientPhone: map['client_phone'] as String?,
    notes: map['notes'] as String?,
    signerName: map['signer_name'] as String?,
    signerRole: map['signer_role'] as String?,
    signaturePath: map['signature_path'] as String?,
    signedAtUtc: (map['signed_at_utc'] as num?)?.toInt(),
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'report_number': reportNumber,
    'name': name,
    'work_order': workOrder,
    'client_name': clientName,
    'client_phone': clientPhone,
    'address': address,
    'notes': notes,
    'status': status.dbValue,
    'revision_number': revisionNumber,
    'signer_name': signerName,
    'signer_role': signerRole,
    'signature_path': signaturePath,
    'signed_at_utc': signedAtUtc,
    'created_at_utc': createdAtUtc,
    'updated_at_utc': updatedAtUtc,
  };

  /// Editable fields only. Signature and status transitions belong to the
  /// repository (signing and revocation are audited transitions, not edits).
  ProjectModel copyWith({
    String? name,
    String? workOrder,
    String? clientName,
    String? clientPhone,
    String? address,
    String? notes,
  }) => ProjectModel(
    id: id,
    reportNumber: reportNumber,
    name: name ?? this.name,
    workOrder: workOrder ?? this.workOrder,
    clientName: clientName ?? this.clientName,
    clientPhone: clientPhone ?? this.clientPhone,
    address: address ?? this.address,
    notes: notes ?? this.notes,
    status: status,
    revisionNumber: revisionNumber,
    photoCount: photoCount,
    signerName: signerName,
    signerRole: signerRole,
    signaturePath: signaturePath,
    signedAtUtc: signedAtUtc,
    createdAtUtc: createdAtUtc,
    updatedAtUtc: updatedAtUtc,
  );
}
