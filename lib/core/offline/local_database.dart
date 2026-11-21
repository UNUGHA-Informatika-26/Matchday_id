import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class OfflineDatabaseStatus {
  const OfflineDatabaseStatus({
    this.isOffline = false,
    this.pendingChanges = 0,
    this.lastSyncError,
  });

  final bool isOffline;
  final int pendingChanges;
  final String? lastSyncError;
}

class OfflineWriteQueued implements Exception {
  const OfflineWriteQueued(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Device-local SQLite cache and a small, user-scoped outbox.
///
/// Only non-sensitive competition data and drafts for tournaments, teams, and
/// players belong here. Identity numbers and identity-document paths/content
/// must never be cached in this database.
class LocalDatabase {
  LocalDatabase._(this._database);

  static const _uuid = Uuid();
  static const _version = 1;
  final Database _database;
  final ValueNotifier<OfflineDatabaseStatus> status = ValueNotifier(
    const OfflineDatabaseStatus(),
  );
  final Set<String> _allowedOutboxTables = {'tournaments', 'teams', 'players'};

  static Future<LocalDatabase> open({String? databasePath}) async {
    final resolvedPath =
        databasePath ?? path.join(await getDatabasesPath(), 'matchday_id.db');
    final database = await openDatabase(
      resolvedPath,
      version: _version,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.execute('PRAGMA secure_delete = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE cached_collections (
            user_id TEXT NOT NULL,
            cache_key TEXT NOT NULL,
            json_data TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            PRIMARY KEY (user_id, cache_key)
          )
        ''');
        await db.execute('''
          CREATE TABLE pending_mutations (
            id TEXT PRIMARY KEY,
            user_id TEXT NOT NULL,
            table_name TEXT NOT NULL CHECK (table_name IN ('tournaments', 'teams', 'players')),
            operation TEXT NOT NULL CHECK (operation IN ('insert', 'update')),
            record_id TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            created_at TEXT NOT NULL,
            last_error TEXT
          )
        ''');
        await db.execute(
          'CREATE INDEX pending_mutations_user_order_idx '
          'ON pending_mutations(user_id, created_at, id)',
        );
      },
    );
    return LocalDatabase._(database);
  }

  Future<List<Map<String, dynamic>>> readThrough({
    required String userId,
    required String cacheKey,
    required Future<List<Map<String, dynamic>>> Function() fetchRemote,
    required SupabaseClient client,
  }) async {
    await syncPending(client: client, userId: userId);
    try {
      final rows = await fetchRemote();
      await cacheRows(userId: userId, cacheKey: cacheKey, rows: rows);
      await _publishStatus(userId: userId, isOffline: false);
      return rows;
    } catch (error) {
      if (!_isNetworkFailure(error)) rethrow;
      final cached = await readCachedRows(userId: userId, cacheKey: cacheKey);
      await _publishStatus(userId: userId, isOffline: true);
      if (cached == null) rethrow;
      return cached;
    }
  }

  Future<void> cacheRows({
    required String userId,
    required String cacheKey,
    required List<Map<String, dynamic>> rows,
  }) async {
    await _database.insert('cached_collections', {
      'user_id': userId,
      'cache_key': cacheKey,
      'json_data': jsonEncode(rows),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>?> readCachedRows({
    required String userId,
    required String cacheKey,
  }) async {
    final result = await _database.query(
      'cached_collections',
      columns: ['json_data'],
      where: 'user_id = ? AND cache_key = ?',
      whereArgs: [userId, cacheKey],
      limit: 1,
    );
    if (result.isEmpty) return null;
    final decoded = jsonDecode(result.first['json_data']! as String) as List;
    return decoded
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<Map<String, dynamic>?> findCachedRecord({
    required String userId,
    required String recordId,
  }) async {
    final collections = await _database.query(
      'cached_collections',
      columns: ['json_data'],
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    for (final collection in collections) {
      final decoded = jsonDecode(collection['json_data']! as String) as List;
      for (final item in decoded.whereType<Map>()) {
        final row = Map<String, dynamic>.from(item);
        if ('${row['id'] ?? ''}' == recordId) return row;
      }
    }
    return null;
  }

  Future<String> queueInsert({
    required String userId,
    required String table,
    required Map<String, dynamic> payload,
    required String cacheKey,
  }) async {
    _validateOutbox(table, 'insert', userId, payload);
    final recordId = '${payload['id'] ?? _uuid.v4()}';
    final row = {...payload, 'id': recordId};
    if (table == 'players' &&
        await findCachedRecord(
              userId: userId,
              recordId: '${payload['team_id'] ?? ''}',
            ) ==
            null) {
      throw const FormatException(
        'Tim belum tersimpan di perangkat. Hubungkan internet untuk memuat tim sebelum menambah pemain.',
      );
    }
    await _queue(
      userId: userId,
      table: table,
      operation: 'insert',
      recordId: recordId,
      payload: row,
    );
    await _applyCachedRow(userId, cacheKey, recordId, row);
    final aliases = switch (table) {
      'tournaments' => [
        'workspace:organizer_tournaments:$userId',
        'competition:tournaments:$userId:all:$userId',
      ],
      'teams' => [
        'workspace:managed_teams:$userId',
        'competition:teams:$userId',
      ],
      'players' => <String>[],
      _ => <String>[],
    };
    for (final alias in aliases.where((key) => key != cacheKey)) {
      await _applyCachedRow(userId, alias, recordId, row);
    }
    await _publishStatus(userId: userId, isOffline: true);
    return recordId;
  }

  Future<void> queueUpdate({
    required String userId,
    required String table,
    required String recordId,
    required Map<String, dynamic> payload,
    required String cacheKey,
  }) async {
    _validateOutbox(table, 'update', userId, payload);
    final existing = await findCachedRecord(userId: userId, recordId: recordId);
    if (existing == null) {
      throw const OfflineWriteQueued(
        'Data ini belum tersimpan di perangkat. Hubungkan internet untuk memuatnya sebelum mengedit.',
      );
    }
    final ownerField = table == 'tournaments' ? 'organizer_id' : 'owner_id';
    if (table != 'players' && existing[ownerField] != userId) {
      throw const AuthException('Data ini bukan milik akun yang aktif.');
    }
    final mergedPayload = {...existing, ...payload};
    if (table == 'players' &&
        await findCachedRecord(
              userId: userId,
              recordId: '${mergedPayload['team_id'] ?? ''}',
            ) ==
            null) {
      throw const AuthException('Tim pemain tidak tersedia di cache akun ini.');
    }
    await _queue(
      userId: userId,
      table: table,
      operation: 'update',
      recordId: recordId,
      payload: mergedPayload,
    );
    await _applyCachedRow(userId, cacheKey, recordId, mergedPayload);
    await _publishStatus(userId: userId, isOffline: true);
  }

  Future<void> syncPending({
    required SupabaseClient client,
    required String userId,
  }) async {
    final mutations = await _database.query(
      'pending_mutations',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'created_at, id',
    );
    var networkFailure = false;
    String? syncError;
    for (final mutation in mutations) {
      final table = mutation['table_name']! as String;
      final operation = mutation['operation']! as String;
      final recordId = mutation['record_id']! as String;
      final payload = Map<String, dynamic>.from(
        jsonDecode(mutation['payload_json']! as String) as Map,
      );
      try {
        if (client.auth.currentUser?.id != userId) return;
        if (table == 'tournaments' && payload['organizer_id'] != userId) {
          throw const AuthException('Panitia pemilik turnamen sudah berubah.');
        }
        if (table == 'teams' && payload['owner_id'] != userId) {
          throw const AuthException('Pemilik tim tidak sesuai akun aktif.');
        }
        if (operation == 'insert') {
          await client.from(table).upsert(payload, onConflict: 'id');
        } else {
          final query = await client
              .from(table)
              .update(payload)
              .eq('id', recordId)
              .select('id')
              .maybeSingle();
          if (query == null) {
            throw const AuthException(
              'Perubahan ditolak oleh hak akses database. Hubungi panitia atau pemilik tim.',
            );
          }
        }
        await _database.delete(
          'pending_mutations',
          where: 'id = ?',
          whereArgs: [mutation['id']],
        );
      } catch (error) {
        await _database.update(
          'pending_mutations',
          {'last_error': error.toString()},
          where: 'id = ?',
          whereArgs: [mutation['id']],
        );
        networkFailure = _isNetworkFailure(error);
        syncError = error.toString();
        break;
      }
    }
    await _publishStatus(
      userId: userId,
      isOffline: networkFailure,
      lastSyncError: syncError,
    );
  }

  Future<void> refreshStatus(String userId) async =>
      _publishStatus(userId: userId, isOffline: false);

  Future<void> _queue({
    required String userId,
    required String table,
    required String operation,
    required String recordId,
    required Map<String, dynamic> payload,
  }) async {
    final existing = await _database.query(
      'pending_mutations',
      columns: ['id'],
      where: 'user_id = ? AND table_name = ? AND record_id = ?',
      whereArgs: [userId, table, recordId],
      limit: 1,
    );
    final pendingId = existing.isEmpty
        ? _uuid.v4()
        : existing.first['id']! as String;
    final oldOperation = await _database.query(
      'pending_mutations',
      columns: ['operation'],
      where: 'id = ?',
      whereArgs: [pendingId],
      limit: 1,
    );
    final effectiveOperation =
        oldOperation.isNotEmpty && oldOperation.first['operation'] == 'insert'
        ? 'insert'
        : operation;
    await _database.insert('pending_mutations', {
      'id': pendingId,
      'user_id': userId,
      'table_name': table,
      'operation': effectiveOperation,
      'record_id': recordId,
      'payload_json': jsonEncode(payload),
      'created_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _applyCachedRow(
    String userId,
    String cacheKey,
    String recordId,
    Map<String, dynamic> patch,
  ) async {
    final collections = await _database.query(
      'cached_collections',
      columns: ['cache_key', 'json_data'],
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    var found = false;
    var targetFound = false;
    for (final collection in collections) {
      final key = collection['cache_key']! as String;
      if (key == cacheKey) targetFound = true;
      final decoded = jsonDecode(collection['json_data']! as String) as List;
      final rows = decoded
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
      final index = rows.indexWhere((row) => '${row['id'] ?? ''}' == recordId);
      if (index == -1 && key != cacheKey) continue;
      found = true;
      if (index == -1) {
        rows.insert(0, patch);
      } else {
        rows[index] = {...rows[index], ...patch};
      }
      await cacheRows(userId: userId, cacheKey: key, rows: rows);
    }
    if (!found || !targetFound) {
      await cacheRows(userId: userId, cacheKey: cacheKey, rows: [patch]);
    }
  }

  void _validateOutbox(
    String table,
    String operation,
    String userId,
    Map<String, dynamic> payload,
  ) {
    if (!_allowedOutboxTables.contains(table) ||
        !{'insert', 'update'}.contains(operation)) {
      throw const FormatException(
        'Perubahan ini memerlukan koneksi internet untuk validasi Supabase.',
      );
    }
    if (table == 'tournaments' &&
        ((payload['organizer_id'] != null &&
                payload['organizer_id'] != userId) ||
            (operation == 'insert' && payload['organizer_id'] == null))) {
      throw const AuthException('Turnamen harus dimiliki akun Panitia aktif.');
    }
    if (table == 'teams' &&
        ((payload['owner_id'] != null && payload['owner_id'] != userId) ||
            (operation == 'insert' && payload['owner_id'] == null))) {
      throw const AuthException('Tim harus dimiliki akun Manager aktif.');
    }
  }

  Future<void> _publishStatus({
    required String userId,
    required bool isOffline,
    String? lastSyncError,
  }) async {
    final count =
        Sqflite.firstIntValue(
          await _database.rawQuery(
            'SELECT COUNT(*) FROM pending_mutations WHERE user_id = ?',
            [userId],
          ),
        ) ??
        0;
    status.value = OfflineDatabaseStatus(
      isOffline: isOffline,
      pendingChanges: count,
      lastSyncError: lastSyncError,
    );
  }

  static bool _isNetworkFailure(Object error) {
    final text = error.toString().toLowerCase();
    final transportFailure = [
      'socketexception',
      'clientexception',
      'clientfailed to fetch',
      'failed to fetch',
      'failed host lookup',
      'network is unreachable',
      'connection refused',
      'connection reset',
      'connection closed',
      'timed out',
      'timeout',
    ].any(text.contains);
    if (transportFailure) return true;
    if (error is AuthException || error is PostgrestException) return false;
    return false;
  }

  static bool isNetworkFailure(Object error) => _isNetworkFailure(error);

  Future<void> close() => _database.close();
}
