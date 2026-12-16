import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Table names, referenced by the repositories so no SQL string is duplicated.
abstract final class DbTables {
  static const String projects = 'projects';
  static const String photos = 'photos';
  static const String settings = 'settings';
}

/// Owns the sqflite connection: schema creation, the foreign-key pragma and the
/// single open handle shared by every repository.
class AppDatabase {
  AppDatabase({String? path}) : _overridePath = path;

  /// Process-wide handle. Tests can build their own instance with [path].
  static final AppDatabase instance = AppDatabase();

  static const int schemaVersion = 1;
  static const String fileName = 'workproof.db';

  final String? _overridePath;
  Future<Database>? _opening;

  /// Lazily opens the database; concurrent callers await the same open.
  Future<Database> get database async {
    final existing = _opening;
    if (existing != null) return existing;

    final opener = _open();
    _opening = opener;
    try {
      return await opener;
    } catch (_) {
      // A failed open must not be cached forever.
      if (identical(_opening, opener)) _opening = null;
      rethrow;
    }
  }

  Future<Database> _open() async {
    final path = _overridePath ?? p.join(await getDatabasesPath(), fileName);
    return openDatabase(
      path,
      version: schemaVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
    );
  }

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening == null) return;
    final db = await opening;
    await db.close();
  }

  Future<void> _onConfigure(Database db) async {
    // Cascading deletes are how photos disappear with their project.
    await db.execute('PRAGMA foreign_keys = ON;');
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE ${DbTables.projects} (
        id TEXT PRIMARY KEY,
        report_number TEXT NOT NULL,
        name TEXT NOT NULL,
        work_order TEXT,
        client_name TEXT NOT NULL,
        client_phone TEXT,
        address TEXT NOT NULL,
        notes TEXT,
        status TEXT NOT NULL DEFAULT 'active',
        revision_number INTEGER NOT NULL DEFAULT 1,
        signer_name TEXT,
        signer_role TEXT,
        signature_path TEXT,
        signed_at_utc INTEGER,
        created_at_utc INTEGER NOT NULL,
        updated_at_utc INTEGER NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE ${DbTables.photos} (
        id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        stage TEXT NOT NULL,
        original_path TEXT NOT NULL,
        stamped_path TEXT NOT NULL,
        thumb_path TEXT NOT NULL,
        captured_at_utc INTEGER NOT NULL,
        timezone_offset_minutes INTEGER NOT NULL,
        latitude REAL,
        longitude REAL,
        location_accuracy_m REAL,
        location_status TEXT NOT NULL DEFAULT 'unavailable',
        address TEXT,
        address_source TEXT NOT NULL DEFAULT 'none',
        note TEXT,
        include_in_quick_report INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (project_id) REFERENCES ${DbTables.projects} (id)
          ON DELETE CASCADE
      )
    ''');

    batch.execute(
      'CREATE INDEX idx_photos_project_stage '
      'ON ${DbTables.photos} (project_id, stage)',
    );

    batch.execute('''
      CREATE TABLE ${DbTables.settings} (
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');

    await batch.commit(noResult: true);
  }
}
