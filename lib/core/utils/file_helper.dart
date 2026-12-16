import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Subdirectories of a single job, per the sandbox layout in PLAN.md.
enum ProjectFolder {
  originals('originals'),
  stamped('stamped'),
  thumbs('thumbs'),
  signature('signature'),
  reports('reports');

  const ProjectFolder(this.folderName);

  final String folderName;
}

/// The only place that knows where files live on disk.
///
/// Layout under the application documents directory:
/// `branding/business_logo.png` and `jobs/<project_id>/<originals|stamped|thumbs|signature>/`.
abstract final class FileHelper {
  static Future<Directory> appDirectory() => getApplicationDocumentsDirectory();

  static Future<Directory> brandingDirectory() async =>
      ensureDirectory(p.join((await appDirectory()).path, 'branding'));

  /// `branding/business_logo.png` — one logo per device, printed on reports.
  static Future<String> brandingLogoPath() async =>
      p.join((await brandingDirectory()).path, 'business_logo.png');

  /// `jobs/<projectId>/signature/sig_rev_<revision>.png`, the acknowledgment
  /// captured on screen for that revision.
  static Future<String> signatureFile(String projectId, int revision) async {
    final directory = await projectFolder(projectId, ProjectFolder.signature);
    return p.join(directory.path, 'sig_rev_$revision.png');
  }

  /// `jobs/<projectId>/reports/<fileName>`, the generated PDF the user shares.
  static Future<String> reportFile(String projectId, String fileName) async {
    final directory = await projectFolder(projectId, ProjectFolder.reports);
    return p.join(directory.path, fileName);
  }

  static Future<Directory> jobsDirectory() async =>
      Directory(p.join((await appDirectory()).path, 'jobs'));

  static Future<Directory> projectDirectory(String projectId) async =>
      Directory(p.join((await appDirectory()).path, 'jobs', projectId));

  static Future<Directory> projectFolder(
    String projectId,
    ProjectFolder folder,
  ) async => ensureDirectory(
    p.join((await projectDirectory(projectId)).path, folder.folderName),
  );

  /// Creates [directory] (and parents) if missing.
  static Future<Directory> ensureDirectory(String path) async {
    final directory = Directory(path);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  /// Deletes [path] if it points at an existing file. Returns whether a file
  /// was removed. Null, empty and already-missing paths are no-ops.
  static Future<bool> deleteFileIfExists(String? path) async {
    if (path == null || path.isEmpty) return false;
    final file = File(path);
    if (!await file.exists()) return false;
    await file.delete();
    return true;
  }

  /// Deletes a directory tree if present. Returns whether anything was removed.
  static Future<bool> deleteDirectoryIfExists(Directory directory) async {
    if (!await directory.exists()) return false;
    await directory.delete(recursive: true);
    return true;
  }
}
