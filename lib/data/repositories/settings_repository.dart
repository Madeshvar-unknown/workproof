import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../models/business_profile_model.dart';

/// Reads and writes the `settings` key/value table.
class SettingsRepository {
  SettingsRepository(this._database);

  final AppDatabase _database;

  /// Returns every stored key whose value is not NULL.
  Future<Map<String, String>> readAll() async {
    final db = await _database.database;
    final rows = await db.query(DbTables.settings, columns: ['key', 'value']);
    return {
      for (final row in rows)
        if (row['value'] != null) row['key'] as String: row['value'] as String,
    };
  }

  Future<String?> read(String key) async {
    final db = await _database.database;
    final rows = await db.query(
      DbTables.settings,
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  /// Writes [value], or removes the key when [value] is null.
  Future<void> write(String key, String? value) async {
    final db = await _database.database;
    if (value == null) {
      await db.delete(DbTables.settings, where: 'key = ?', whereArgs: [key]);
      return;
    }
    await db.insert(DbTables.settings, {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<BusinessProfileModel> loadBusinessProfile() async =>
      BusinessProfileModel.fromSettings(await readAll());

  /// Every key a save touches. A null value means "remove this key" — that is
  /// how a removed logo stays removed on the next load instead of coming back
  /// from the stored path.
  static Map<String, String?> profileWrites(BusinessProfileModel profile) => {
    ...profile.toSettings(),
    BusinessProfileModel.keyLogoPath: profile.logoPath,
  };

  /// Persists the profile, deleting the keys [profileWrites] reports as null.
  Future<void> saveBusinessProfile(BusinessProfileModel profile) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final entry in profileWrites(profile).entries) {
        final value = entry.value;
        if (value == null) {
          await txn.delete(
            DbTables.settings,
            where: 'key = ?',
            whereArgs: [entry.key],
          );
        } else {
          await txn.insert(DbTables.settings, {
            'key': entry.key,
            'value': value,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
    });
  }
}
