import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/constants/app_limits.dart';
import '../../core/utils/file_helper.dart';
import '../db/app_database.dart';
import '../models/photo_model.dart';
import 'project_repository.dart';

/// A saved photo plus the revision that had to be revoked to save it.
typedef PhotoInsertResult = ({PhotoModel photo, int? revokedRevision});

/// All reads and writes of the `photos` table, including the Quick Report
/// selection rules and immediate file cleanup on delete.
class PhotoRepository {
  PhotoRepository(this._database);

  final AppDatabase _database;

  /// Before → During → After, oldest capture first inside each stage.
  Future<List<PhotoModel>> fetchForProject(String projectId) async {
    final db = await _database.database;
    final rows = await db.query(
      DbTables.photos,
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy:
          "CASE stage WHEN 'before' THEN 0 WHEN 'during' THEN 1 ELSE 2 END, "
          'captured_at_utc ASC',
    );
    return rows.map(PhotoModel.fromMap).toList(growable: false);
  }

  /// Photos grouped for the workspace tabs and the PDF sections. Every stage is
  /// present, so callers never have to null-check a tab.
  Future<Map<PhotoStage, List<PhotoModel>>> fetchGroupedByStage(
    String projectId,
  ) async {
    final grouped = {
      for (final stage in PhotoStage.values) stage: <PhotoModel>[],
    };
    for (final photo in await fetchForProject(projectId)) {
      grouped[photo.stage]!.add(photo);
    }
    return grouped;
  }

  Future<PhotoModel?> findById(String photoId) async {
    final db = await _database.database;
    final rows = await db.query(
      DbTables.photos,
      where: 'id = ?',
      whereArgs: [photoId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return PhotoModel.fromMap(rows.first);
  }

  /// Saves an already-processed photo (files must exist on disk).
  ///
  /// Unless [starForQuickReport] is false, the first two Before and two After
  /// photos are starred automatically, never exceeding four per job.
  Future<PhotoInsertResult> insert(
    PhotoModel photo, {
    bool starForQuickReport = true,
  }) async {
    final db = await _database.database;
    final nowUtc = DateTime.now().toUtc().millisecondsSinceEpoch;
    var effective = photo;
    SignatureRevocation? revocation;

    await db.transaction((txn) async {
      final star =
          starForQuickReport &&
          await _shouldAutoStar(txn, photo) &&
          !photo.includeInQuickReport;
      effective = photo.copyWith(
        includeInQuickReport: star || photo.includeInQuickReport,
      );

      await txn.insert(DbTables.photos, effective.toMap());
      await _touchProject(txn, photo.projectId, nowUtc);
      revocation = await ProjectRepository.revokeSignatureInTransaction(
        txn,
        photo.projectId,
        nowUtc: nowUtc,
      );
    });

    await ProjectRepository.discardRevokedSignature(revocation);
    return (photo: effective, revokedRevision: revocation?.revisionNumber);
  }

  /// Edits a photo note. Returns the new revision when this reopened a signed
  /// job, otherwise null.
  Future<int?> updateNote(String photoId, String? note) async {
    final db = await _database.database;
    final nowUtc = DateTime.now().toUtc().millisecondsSinceEpoch;
    final trimmed = note?.trim();
    SignatureRevocation? revocation;

    await db.transaction((txn) async {
      final projectId = await _projectIdOf(txn, photoId);
      if (projectId == null) return;

      await txn.update(
        DbTables.photos,
        {'note': _nullIfBlank(trimmed)},
        where: 'id = ?',
        whereArgs: [photoId],
      );
      await _touchProject(txn, projectId, nowUtc);
      revocation = await ProjectRepository.revokeSignatureInTransaction(
        txn,
        projectId,
        nowUtc: nowUtc,
      );
    });

    await ProjectRepository.discardRevokedSignature(revocation);
    return revocation?.revisionNumber;
  }

  /// Stars/unstars a photo for the 1-page Quick Report.
  ///
  /// Returns false when the four-photo budget is already spent. Starring is a
  /// report-selection change, not a documentation edit, so it never revokes a
  /// signature.
  Future<bool> setStarredForQuickReport(String photoId, bool starred) async {
    final db = await _database.database;

    return db.transaction((txn) async {
      final projectId = await _projectIdOf(txn, photoId);
      if (projectId == null) return false;

      if (starred) {
        final used =
            Sqflite.firstIntValue(
              await txn.rawQuery(
                'SELECT COUNT(*) FROM ${DbTables.photos} '
                'WHERE project_id = ? AND include_in_quick_report = 1 AND id <> ?',
                [projectId, photoId],
              ),
            ) ??
            0;
        if (used >= AppLimits.quickReportMaxPhotos) return false;
      }

      await txn.update(
        DbTables.photos,
        {'include_in_quick_report': starred ? 1 : 0},
        where: 'id = ?',
        whereArgs: [photoId],
      );
      return true;
    });
  }

  /// Deletes the photo row, then its three files. Returns the new revision when
  /// this reopened a signed job.
  Future<int?> delete(String photoId) async {
    final db = await _database.database;
    final nowUtc = DateTime.now().toUtc().millisecondsSinceEpoch;
    final removed = await findById(photoId);
    if (removed == null) return null;

    SignatureRevocation? revocation;
    await db.transaction((txn) async {
      await txn.delete(DbTables.photos, where: 'id = ?', whereArgs: [photoId]);
      await _touchProject(txn, removed.projectId, nowUtc);
      revocation = await ProjectRepository.revokeSignatureInTransaction(
        txn,
        removed.projectId,
        nowUtc: nowUtc,
      );
    });

    await ProjectRepository.discardRevokedSignature(revocation);
    await _deletePhotoFiles(removed);
    return revocation?.revisionNumber;
  }

  Future<bool> _shouldAutoStar(Transaction txn, PhotoModel photo) async {
    if (photo.stage == PhotoStage.during) return false;

    final stageCount =
        Sqflite.firstIntValue(
          await txn.rawQuery(
            'SELECT COUNT(*) FROM ${DbTables.photos} '
            'WHERE project_id = ? AND stage = ?',
            [photo.projectId, photo.stage.dbValue],
          ),
        ) ??
        0;
    if (stageCount >= AppLimits.quickReportPerStage) return false;

    final starred =
        Sqflite.firstIntValue(
          await txn.rawQuery(
            'SELECT COUNT(*) FROM ${DbTables.photos} '
            'WHERE project_id = ? AND include_in_quick_report = 1',
            [photo.projectId],
          ),
        ) ??
        0;
    return starred < AppLimits.quickReportMaxPhotos;
  }

  Future<String?> _projectIdOf(Transaction txn, String photoId) async {
    final rows = await txn.query(
      DbTables.photos,
      columns: ['project_id'],
      where: 'id = ?',
      whereArgs: [photoId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['project_id'] as String?;
  }

  Future<void> _touchProject(
    Transaction txn,
    String projectId,
    int nowUtc,
  ) async {
    await txn.update(
      DbTables.projects,
      {'updated_at_utc': nowUtc},
      where: 'id = ?',
      whereArgs: [projectId],
    );
  }

  Future<void> _deletePhotoFiles(PhotoModel photo) async {
    for (final path in [
      photo.originalPath,
      photo.stampedPath,
      photo.thumbPath,
    ]) {
      try {
        await FileHelper.deleteFileIfExists(path);
      } catch (error, stack) {
        debugPrint('Could not delete photo file $path: $error\n$stack');
      }
    }
  }
}

String? _nullIfBlank(String? value) =>
    value == null || value.isEmpty ? null : value;
