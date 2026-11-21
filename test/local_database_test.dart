import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:matchday_id/core/offline/local_database.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory temporaryDirectory;
  late LocalDatabase database;
  late SupabaseClient client;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'matchday-offline-test-',
    );
    database = await LocalDatabase.open(
      databasePath:
          '${temporaryDirectory.path}${Platform.pathSeparator}test.db',
    );
    client = SupabaseClient('https://example.supabase.co', 'test-anon-key');
  });

  tearDown(() async {
    await database.close();
    await client.dispose();
    await temporaryDirectory.delete(recursive: true);
  });

  test('returns cached rows when the remote request is offline', () async {
    await database.cacheRows(
      userId: 'manager-a',
      cacheKey: 'teams',
      rows: [
        {'id': 'team-1', 'name': 'Mapala FC'},
      ],
    );

    final rows = await database.readThrough(
      userId: 'manager-a',
      cacheKey: 'teams',
      fetchRemote: () async => throw const SocketException('offline'),
      client: client,
    );

    expect(rows, hasLength(1));
    expect(rows.single['name'], 'Mapala FC');
    expect(database.status.value.isOffline, isTrue);
  });

  test('keeps cached data isolated by signed-in user', () async {
    await database.cacheRows(
      userId: 'manager-a',
      cacheKey: 'teams',
      rows: [
        {'id': 'team-a', 'name': 'Team A'},
      ],
    );

    await expectLater(
      database.readThrough(
        userId: 'manager-b',
        cacheKey: 'teams',
        fetchRemote: () async => throw const SocketException('offline'),
        client: client,
      ),
      throwsA(isA<SocketException>()),
    );
  });

  test('stores a tournament draft in the offline outbox and cache', () async {
    final id = await database.queueInsert(
      userId: 'organizer-a',
      table: 'tournaments',
      payload: {'organizer_id': 'organizer-a', 'name': 'Turnamen Komunitas'},
      cacheKey: 'organizer-tournaments',
    );

    final rows = await database.readThrough(
      userId: 'organizer-a',
      cacheKey: 'organizer-tournaments',
      fetchRemote: () async => throw const SocketException('offline'),
      client: client,
    );

    expect(rows.single['id'], id);
    expect(rows.single['name'], 'Turnamen Komunitas');
    expect(database.status.value.pendingChanges, 1);
    expect(database.status.value.isOffline, isTrue);
  });
}
