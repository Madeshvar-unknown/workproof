import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db/app_database.dart';
import '../data/models/photo_model.dart';
import '../data/repositories/photo_repository.dart';
import '../services/photo_stamp_service.dart';
import 'project_providers.dart';

final photoRepositoryProvider = Provider<PhotoRepository>(
  (ref) => PhotoRepository(AppDatabase.instance),
);

/// Photos of one job, keyed by project id.
///
/// Every mutation reloads from the repository rather than patching state, so
/// the auto-starred flag and the revision number always match what SQLite
/// actually stored.
final photoListProvider =
    AsyncNotifierProvider.family<PhotoListNotifier, List<PhotoModel>, String>(
      PhotoListNotifier.new,
    );

class PhotoListNotifier extends AsyncNotifier<List<PhotoModel>> {
  PhotoListNotifier(this.projectId);

  final String projectId;

  PhotoRepository get _repository => ref.read(photoRepositoryProvider);

  @override
  Future<List<PhotoModel>> build() =>
      ref.watch(photoRepositoryProvider).fetchForProject(projectId);

  /// Saves an already-processed capture. Returns the revision that had to be
  /// revoked, so the workspace can announce it.
  Future<int?> addPhoto(StampedPhoto output, StampRequest request) async {
    final result = await _repository.insert(
      PhotoModel(
        id: request.photoId,
        projectId: projectId,
        stage: request.stage,
        originalPath: output.originalPath,
        stampedPath: output.stampedPath,
        thumbPath: output.thumbPath,
        capturedAtUtc: request.capturedAtUtc,
        timezoneOffsetMinutes: request.timezoneOffsetMinutes,
        latitude: request.latitude,
        longitude: request.longitude,
        locationAccuracyM: request.accuracyM,
        locationStatus: request.locationStatus,
        address: request.address ?? request.jobAddress,
        addressSource: request.addressSource,
      ),
    );
    await _reload();
    _refreshProjects();
    return result.revokedRevision;
  }

  /// Stars/unstars for the Quick Report. False means the four-photo budget is
  /// already spent and nothing changed.
  Future<bool> setStarred(String photoId, bool starred) async {
    final changed = await _repository.setStarredForQuickReport(
      photoId,
      starred,
    );
    if (changed) await _reload();
    return changed;
  }

  Future<int?> updateNote(String photoId, String? note) async {
    final revokedRevision = await _repository.updateNote(photoId, note);
    await _reload();
    _refreshProjects();
    return revokedRevision;
  }

  Future<int?> deletePhoto(String photoId) async {
    final revokedRevision = await _repository.delete(photoId);
    await _reload();
    _refreshProjects();
    return revokedRevision;
  }

  Future<void> reload() => _reload();

  /// Refreshes the list without flashing the grid back to a spinner.
  Future<void> _reload() async {
    state = await AsyncValue.guard(
      () => _repository.fetchForProject(projectId),
    );
  }

  /// The dashboard and the workspace header read the job's revision and
  /// status from the project list, which every photo edit moves forward.
  void _refreshProjects() {
    ref.invalidate(projectListProvider);
  }
}

/// Photos grouped for the three workspace tabs. Every stage is present.
final groupedPhotosProvider =
    Provider.family<Map<PhotoStage, List<PhotoModel>>, String>((
      ref,
      projectId,
    ) {
      final grouped = {
        for (final stage in PhotoStage.values) stage: <PhotoModel>[],
      };
      for (final photo
          in ref.watch(photoListProvider(projectId)).value ??
              const <PhotoModel>[]) {
        grouped[photo.stage]!.add(photo);
      }
      return grouped;
    });
