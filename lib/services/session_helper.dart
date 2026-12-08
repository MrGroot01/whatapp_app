import 'package:sqflite/sqflite.dart';
import 'database_helper.dart';

class SessionHelper {
  static Future<Database> _db() async {
    final db = await DatabaseHelper.getDatabase();
    await db.execute(
      'CREATE TABLE IF NOT EXISTS session (id INTEGER PRIMARY KEY, email TEXT)',
    );
    return db;
  }

  static Future<void> saveSession(String email) async {
    final db = await _db();
    await db.insert(
      'session',
      {'id': 1, 'email': email.toLowerCase()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<String?> getSession() async {
    final db = await _db();
    final rows = await db.query('session', where: 'id = ?', whereArgs: [1]);
    if (rows.isEmpty) return null;
    return rows.first['email'] as String?;
  }

  static Future<void> clearSession() async {
    final db = await _db();
    await db.delete('session');
  }
}