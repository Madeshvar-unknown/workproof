import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/file_helper.dart';
import '../db/app_database.dart';
import '../models/project_model.dart';

/// Outcome of a job write that may have revoked an existing acknowledgment.
class ProjectWriteResult {
  const ProjectWriteResult(this.project, {this.revokedRevision});

  final ProjectModel project;

  /// Revision created because a completed job was modified, otherwise null.
  final int? revokedRevision;
}

/// A cleared acknowledgment. The file must be deleted only after the database
/// transaction that cleared the row has committed — a rollback must never leave
/// the row pointing at a deleted signature.
typedef SignatureRevocation = ({
  int revisionNumber,
  String? clearedSignaturePath,
});

/// All reads and writes of the `projects` table, plus the rules that guard a
/// client acknowledgment (AGENTS.md §2.5) and disk cleanup (§2.4).
class ProjectRepository {
  ProjectRepository(this._database);

  final AppDatabase _database;

  static const Uuid _uuid = Uuid();
  static const String _reportPrefix = 'WP-';
  static const String _nextReportKey = 'counters.next_report_number';

  /// Active jobs first, then most recently touched. Each row carries its photo
  /// count so the dashboard can show the job's size without a second query.
  Future<List<ProjectModel>> fetchAll() async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT p.*, (
        SELECT COUNT(*) FROM ${DbTables.photos} ph WHERE ph.project_id = p.id
      ) AS photo_count
      FROM ${DbTables.projects} p
      ORDER BY CASE p.status WHEN 'active' THEN 0 ELSE 1 END,
               p.updated_at_utc DESC
    ''');
    return rows.map(ProjectModel.fromMap).toList(growable: false);
  }

  Future<ProjectModel?> findById(String id) async {
    final db = await _database.database;
    final rows = await db.query(
      DbTables.projects,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ProjectModel.fromMap(rows.first);
  }

  /// Total stored jobs, used by the free-tier indicator.
  Future<int> count() async {
    final db = await _database.database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM ${DbTables.projects}'),
        ) ??
        0;
  }

  /// Creates an active job and allocates the next `WP-0001` report number.
  Future<ProjectModel> create({
    required String name,
    required String clientName,
    required String address,
    String? clientPhone,
    String? workOrder,
    String? notes,
  }) async {
    final db = await _database.database;
    final nowUtc = DateTime.now().toUtc().millisecondsSinceEpoch;
    late ProjectModel project;

    await db.transaction((txn) async {
      project = ProjectModel(
        id: _uuid.v4(),
        reportNumber: await _allocateReportNumber(txn),
        name: name.trim(),
        clientName: clientName.trim(),
        address: address.trim(),
        workOrder: _optional(workOrder),
        clientPhone: _optional(clientPhone),
        notes: _optional(notes),
        status: ProjectStatus.active,
        revisionNumber: 1,
        createdAtUtc: nowUtc,
        updatedAtUtc: nowUtc,
      );
      await txn.insert(DbTables.projects, project.toMap());
    });

    return project;
  }

  /// Updates the editable job details.
  ///
  /// If the job was already signed, this revokes the client acknowledgment,
  /// bumps the revision and reopens the job (AGENTS.md §2.5). A save that
  /// changes nothing is a no-op, so an accidental "Save" cannot clear a
  /// signature that already covers the job.
  Future<ProjectWriteResult> update(ProjectModel project) async {
    final db = await _database.database;
    final nowUtc = DateTime.now().toUtc().millisecondsSinceEpoch;
    SignatureRevocation? revocation;
    ProjectModel? unchanged;

    await db.transaction((txn) async {
      final rows = await txn.query(
        DbTables.projects,
        where: 'id = ?',
        whereArgs: [project.id],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Job ${project.id} no longer exists.');
      }

      final existing = ProjectModel.fromMap(rows.first);
      final details = _editableDetails(project);

      if (_hasSameDetails(existing, details)) {
        unchanged = existing;
        return;
      }

      await txn.update(
        DbTables.projects,
        {...details, 'updated_at_utc': nowUtc},
        where: 'id = ?',
        whereArgs: [project.id],
      );
      revocation = await revokeSignatureInTransaction(
        txn,
        project.id,
        nowUtc: nowUtc,
      );
    });

    final kept = unchanged;
    if (kept != null) return ProjectWriteResult(kept);

    await discardRevokedSignature(revocation);

    final updated = await findById(project.id);
    if (updated == null) {
      throw StateError('Project ${project.id} disappeared during update.');
    }
    return ProjectWriteResult(
      updated,
      revokedRevision: revocation?.revisionNumber,
    );
  }

  /// The editable columns, already normalised the way they are stored.
  Map<String, Object?> _editableDetails(ProjectModel project) => {
    'name': project.name.trim(),
    'work_order': _optional(project.workOrder),
    'client_name': project.clientName.trim(),
    'client_phone': _optional(project.clientPhone),
    'address': project.address.trim(),
    'notes': _optional(project.notes),
  };

  /// True when [details] would leave the stored row unchanged.
  bool _hasSameDetails(ProjectModel existing, Map<String, Object?> details) {
    final stored = _editableDetails(existing);
    for (final entry in details.entries) {
      if ((stored[entry.key] as String?) != (entry.value as String?)) {
        return false;
      }
    }
    return true;
  }

  /// Deletes the job row (photos cascade) and then its whole job folder.
  Future<void> delete(String projectId) async {
    final db = await _database.database;
    await db.delete(DbTables.projects, where: 'id = ?', whereArgs: [projectId]);
    await _deleteJobFiles(projectId);
  }

  /// Clears an existing client acknowledgment and bumps [projectId]'s revision.
  ///
  /// Static so photo writes can revoke inside their own transaction. Returns
  /// null when the job is missing or not signed.
  static Future<SignatureRevocation?> revokeSignatureInTransaction(
    Transaction txn,
    String projectId, {
    int? nowUtc,
  }) async {
    final rows = await txn.query(
      DbTables.projects,
      columns: ['status', 'revision_number', 'signature_path'],
      where: 'id = ?',
      whereArgs: [projectId],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final row = rows.first;
    if (row['status'] != ProjectStatus.completed.dbValue) return null;

    final revision = ((row['revision_number'] as num?)?.toInt() ?? 1) + 1;
    final signaturePath = row['signature_path'] as String?;

    await txn.update(
      DbTables.projects,
      {
        'status': ProjectStatus.active.dbValue,
        'revision_number': revision,
        'signer_name': null,
        'signer_role': null,
        'signature_path': null,
        'signed_at_utc': null,
        'updated_at_utc':
            nowUtc ?? DateTime.now().toUtc().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [projectId],
    );

    return (revisionNumber: revision, clearedSignaturePath: signaturePath);
  }

  /// Deletes the signature file of a committed revocation.
  static Future<void> discardRevokedSignature(
    SignatureRevocation? revocation,
  ) async {
    if (revocation == null) return;
    try {
      await FileHelper.deleteFileIfExists(revocation.clearedSignaturePath);
    } catch (error, stack) {
      // The database is already consistent; an orphaned PNG is harmless.
      debugPrint('Could not delete revoked signature: $error\n$stack');
    }
  }

  /// Records the client acknowledgment and completes the job.
  ///
  /// The revision number that owns the signature is read and the PNG is written
  /// inside one transaction, so a photo edit that revokes the acknowledgment
  /// cannot interleave and leave `signature_path` pointing at the wrong
  /// revision. The row update is guarded on `status = 'active'`; if it fails the
  /// written file is deleted again, so no orphan points at a signed row.
  Future<void> sign({
    required String projectId,
    required String signerName,
    required String? signerRole,
    required Uint8List signaturePng,
    required int signedAtUtc,
  }) async {
    final db = await _database.database;
    String? writtenPath;

    try {
      await db.transaction((txn) async {
        final rows = await txn.query(
          DbTables.projects,
          columns: ['revision_number'],
          where: 'id = ? AND status = ?',
          whereArgs: [projectId, ProjectStatus.active.dbValue],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw StateError(
            'Job $projectId is not open for a client acknowledgment.',
          );
        }

        final revision = (rows.first['revision_number'] as num?)?.toInt() ?? 1;
        final path = await FileHelper.signatureFile(projectId, revision);
        final file = File(path);
        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }
        await file.writeAsBytes(signaturePng, flush: true);
        writtenPath = path;

        final updated = await txn.update(
          DbTables.projects,
          {
            'status': ProjectStatus.completed.dbValue,
            'signer_name': signerName.trim(),
            'signer_role': _optional(signerRole),
            'signature_path': path,
            'signed_at_utc': signedAtUtc,
            'updated_at_utc': signedAtUtc,
          },
          where: 'id = ? AND status = ?',
          whereArgs: [projectId, ProjectStatus.active.dbValue],
        );
        if (updated != 1) {
          throw StateError('Job $projectId changed while being signed.');
        }
      });
    } catch (_) {
      await FileHelper.deleteFileIfExists(writtenPath);
      rethrow;
    }
  }

  Future<void> _deleteJobFiles(String projectId) async {
    try {
      await FileHelper.deleteDirectoryIfExists(
        await FileHelper.projectDirectory(projectId),
      );
    } catch (error, stack) {
      debugPrint('Could not delete job folder for $projectId: $error\n$stack');
    }
  }

  /// Reads the sequence counter inside [txn]; falls back to the highest existing
  /// report number so a restored database can never hand out a duplicate.
  Future<String> _allocateReportNumber(DatabaseExecutor txn) async {
    final rows = await txn.query(
      DbTables.settings,
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [_nextReportKey],
      limit: 1,
    );
    final stored = rows.isEmpty
        ? null
        : int.tryParse(rows.first['value'] as String? ?? '');

    final next = stored ?? await _highestReportNumber(txn) + 1;

    await txn.insert(DbTables.settings, {
      'key': _nextReportKey,
      'value': '${next + 1}',
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    return '$_reportPrefix${next.toString().padLeft(4, '0')}';
  }

  Future<int> _highestReportNumber(DatabaseExecutor txn) async {
    final rows = await txn.query(DbTables.projects, columns: ['report_number']);
    var highest = 0;
    for (final row in rows) {
      final raw = row['report_number'] as String? ?? '';
      final digits = raw.startsWith(_reportPrefix)
          ? raw.substring(_reportPrefix.length)
          : raw;
      final value = int.tryParse(digits) ?? 0;
      if (value > highest) highest = value;
    }
    return highest;
  }
}

/// Trimmed text, or null when blank, so optional columns stay NULL in SQLite.
String? _optional(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}
