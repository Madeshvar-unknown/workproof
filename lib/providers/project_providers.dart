import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db/app_database.dart';
import '../data/models/project_model.dart';
import '../data/repositories/project_repository.dart';

final projectRepositoryProvider = Provider<ProjectRepository>(
  (ref) => ProjectRepository(AppDatabase.instance),
);

/// The job list shown on the dashboard. Mutations reload it, so the dashboard
/// always reflects the revision number the repository just wrote.
final projectListProvider =
    AsyncNotifierProvider<ProjectListNotifier, List<ProjectModel>>(
      ProjectListNotifier.new,
    );

/// One job from the loaded list, or null while the list is loading or when the
/// job was deleted on another screen.
final projectByIdProvider = Provider.family<ProjectModel?, String>((
  ref,
  projectId,
) {
  for (final project in ref.watch(projectListProvider).value ?? const []) {
    if (project.id == projectId) return project;
  }
  return null;
});

class ProjectListNotifier extends AsyncNotifier<List<ProjectModel>> {
  ProjectRepository get _repository => ref.read(projectRepositoryProvider);

  @override
  Future<List<ProjectModel>> build() =>
      ref.watch(projectRepositoryProvider).fetchAll();

  Future<ProjectModel> createProject({
    required String name,
    required String clientName,
    required String address,
    String? clientPhone,
    String? workOrder,
    String? notes,
  }) async {
    final project = await _repository.create(
      name: name,
      clientName: clientName,
      address: address,
      clientPhone: clientPhone,
      workOrder: workOrder,
      notes: notes,
    );
    await _reload();
    return project;
  }

  Future<ProjectWriteResult> updateProject(ProjectModel project) async {
    final result = await _repository.update(project);
    await _reload();
    return result;
  }

  Future<void> deleteProject(String projectId) async {
    await _repository.delete(projectId);
    await _reload();
  }

  Future<void> reload() => _reload();

  /// Refreshes the list without flashing a loading spinner.
  Future<void> _reload() async {
    state = await AsyncValue.guard(_repository.fetchAll);
  }
}
