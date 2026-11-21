import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/offline/local_database.dart';
import '../domain/tournament_visibility.dart';

class WorkspaceRepository {
  static const _uuid = Uuid();
  WorkspaceRepository(this._client, {this._localDatabase});
  final SupabaseClient? _client;
  final LocalDatabase? _localDatabase;
  SupabaseClient get client =>
      _client ?? (throw const AuthException('Supabase belum dikonfigurasi.'));
  String get _userId =>
      client.auth.currentUser?.id ??
      (throw const AuthException('Sesi berakhir. Silakan masuk kembali.'));

  Future<List<Map<String, dynamic>>> _readThrough(
    String key,
    Future<List<Map<String, dynamic>>> Function() fetch,
  ) {
    final local = _localDatabase;
    if (local == null) return fetch();
    return local.readThrough(
      userId: _userId,
      cacheKey: 'workspace:$key:$_userId',
      fetchRemote: fetch,
      client: client,
    );
  }

  Future<List<Map<String, dynamic>>> organizerTournaments() => _readThrough(
    'organizer_tournaments',
    () async => List<Map<String, dynamic>>.from(
      await client
          .from('tournaments')
          .select('*')
          .eq('organizer_id', _userId)
          .order('created_at', ascending: false),
    ),
  );

  Future<List<Map<String, dynamic>>> managedTeams() =>
      _readThrough('managed_teams', () async {
        final owned = await client
            .from('teams')
            .select('id,name,city,owner_id,logo_url')
            .eq('owner_id', _userId)
            .order('name');
        final memberships = await client
            .from('team_members')
            .select('team_id')
            .eq('user_id', _userId)
            .eq('member_role', 'manager');
        final ids = {
          ...owned.map((row) => row['id'] as String),
          ...memberships.map((row) => row['team_id'] as String),
        }.toList();
        if (ids.isEmpty) return [];
        return List<Map<String, dynamic>>.from(
          await client
              .from('teams')
              .select('id,name,city,owner_id,logo_url')
              .inFilter('id', ids)
              .order('name'),
        );
      });

  Future<List<Map<String, dynamic>>> discoverTournaments() => _readThrough(
    'discover_tournaments',
    () async => List<Map<String, dynamic>>.from(
      await client
          .from('tournaments')
          .select(
            'id,name,description,poster_url,status,start_date,end_date,registration_deadline,location,registration_fee,max_teams,competition_format',
          )
          .inFilter('status', TournamentVisibility.managerStatuses)
          .order('start_date'),
    ),
  );

  Future<List<Map<String, dynamic>>> registrationsForOrganizer(
    List<String> tournamentIds,
  ) => _readThrough(
    'organizer_registrations:${tournamentIds.join(',')}',
    () async {
      if (tournamentIds.isEmpty) return [];
      return List<Map<String, dynamic>>.from(
        await client
            .from('registrations')
            .select(
              'id,tournament_id,team_id,status,rejection_reason,created_at,teams(id,name,city,logo_url,owner_id)',
            )
            .inFilter('tournament_id', tournamentIds)
            .order('created_at', ascending: false),
      );
    },
  );

  Future<List<Map<String, dynamic>>> registrationsForTeams(
    List<String> teamIds,
  ) => _readThrough('team_registrations:${teamIds.join(',')}', () async {
    if (teamIds.isEmpty) return [];
    return List<Map<String, dynamic>>.from(
      await client
          .from('registrations')
          .select(
            'id,tournament_id,team_id,status,rejection_reason,created_at,teams(name),tournaments(*)',
          )
          .inFilter('team_id', teamIds)
          .order('created_at', ascending: false),
    );
  });

  Future<List<Map<String, dynamic>>> matchesForTeams(List<String> teamIds) =>
      _readThrough('team_matches:${teamIds.join(',')}', () async {
        if (teamIds.isEmpty) return [];
        final filter = teamIds
            .map((id) => 'home_team_id.eq.$id,away_team_id.eq.$id')
            .join(',');
        return List<Map<String, dynamic>>.from(
          await client
              .from('matches')
              .select(
                'id,tournament_id,match_date,location,home_score,away_score,status,home:teams!matches_home_team_id_fkey(name),away:teams!matches_away_team_id_fkey(name),tournaments(*)',
              )
              .or(filter)
              .order('match_date'),
        );
      });

  Future<List<Map<String, dynamic>>> matchesForTournaments(
    List<String> tournamentIds,
  ) => _readThrough('tournament_matches:${tournamentIds.join(',')}', () async {
    if (tournamentIds.isEmpty) return [];
    return List<Map<String, dynamic>>.from(
      await client
          .from('matches')
          .select(
            'id,tournament_id,match_date,location,home_score,away_score,status,home:teams!matches_home_team_id_fkey(name),away:teams!matches_away_team_id_fkey(name)',
          )
          .inFilter('tournament_id', tournamentIds)
          .order('match_date'),
    );
  });

  Future<List<Map<String, dynamic>>> visibleAnnouncements() => _readThrough(
    'visible_announcements',
    () async => List<Map<String, dynamic>>.from(
      await client
          .from('announcements')
          .select(
            'id,tournament_id,title,content,created_at,tournaments!announcements_tournament_id_fkey(name)',
          )
          .order('created_at', ascending: false)
          .limit(5),
    ),
  );

  Future<void> createTournament({
    required String name,
    required String location,
    required int? maxTeams,
    required String status,
  }) async {
    if (name.trim().isEmpty) {
      throw const FormatException('Nama turnamen wajib diisi.');
    }
    final payload = <String, dynamic>{
      'id': _uuid.v4(),
      'organizer_id': _userId,
      'name': name.trim(),
      if (location.trim().isNotEmpty) 'location': location.trim(),
      if (maxTeams != null) 'max_teams': maxTeams,
      'status': status,
    };
    try {
      await client.from('tournaments').insert(payload);
    } catch (error) {
      final local = _localDatabase;
      if (local == null || !LocalDatabase.isNetworkFailure(error)) rethrow;
      await local.queueInsert(
        userId: _userId,
        table: 'tournaments',
        payload: payload,
        cacheKey: 'workspace:organizer_tournaments:$_userId',
      );
    }
  }

  Future<void> updateTournamentStatus(String id, String status) async {
    try {
      await client.from('tournaments').update({'status': status}).eq('id', id);
    } catch (error) {
      final local = _localDatabase;
      if (local == null || !LocalDatabase.isNetworkFailure(error)) rethrow;
      await local.queueUpdate(
        userId: _userId,
        table: 'tournaments',
        recordId: id,
        payload: {'status': status},
        cacheKey: 'workspace:organizer_tournaments:$_userId',
      );
    }
  }

  Future<void> createTeam({required String name, required String city}) async {
    if (name.trim().isEmpty) {
      throw const FormatException('Nama tim wajib diisi.');
    }
    final payload = <String, dynamic>{
      'id': _uuid.v4(),
      'owner_id': _userId,
      'name': name.trim(),
      if (city.trim().isNotEmpty) 'city': city.trim(),
    };
    try {
      await client.from('teams').insert(payload);
    } catch (error) {
      final local = _localDatabase;
      if (local == null || !LocalDatabase.isNetworkFailure(error)) rethrow;
      await local.queueInsert(
        userId: _userId,
        table: 'teams',
        payload: payload,
        cacheKey: 'workspace:managed_teams:$_userId',
      );
    }
  }

  Future<String> registerTeam(String tournamentId, String teamId) async {
    final existing = await client
        .from('registrations')
        .select('id,status')
        .eq('tournament_id', tournamentId)
        .eq('team_id', teamId)
        .maybeSingle();
    if (existing != null) {
      final existingId = '${existing['id']}';
      final status = '${existing['status']}';
      if (status == 'pending' || status == 'approved') return existingId;
      if (status == 'rejected' || status == 'cancelled') {
        final reopened = await client.rpc(
          'reopen_team_registration',
          params: {'p_registration_id': existingId},
        );
        return '$reopened';
      }
    }

    final tournament = await client
        .from('tournaments')
        .select('status,registration_deadline')
        .eq('id', tournamentId)
        .single();
    if (tournament['status'] != 'registration_open') {
      throw const FormatException(
        'Pendaftaran turnamen belum dibuka atau sudah ditutup panitia.',
      );
    }
    final deadline = DateTime.tryParse(
      '${tournament['registration_deadline'] ?? ''}',
    );
    if (deadline != null && deadline.isBefore(DateTime.now().toUtc())) {
      throw const FormatException('Batas pendaftaran turnamen sudah lewat.');
    }
    final roster = await client
        .from('players')
        .select('id')
        .eq('team_id', teamId)
        .limit(1);
    if (roster.isEmpty) {
      throw const FormatException(
        'Tambahkan minimal satu pemain ke roster tim sebelum mendaftar.',
      );
    }
    final row = await client
        .from('registrations')
        .insert({
          'tournament_id': tournamentId,
          'team_id': teamId,
          'registered_by': _userId,
          'status': 'pending',
        })
        .select('id')
        .single();
    return '${row['id']}';
  }

  Future<void> decideRegistration(
    String registrationId,
    String status, {
    String? reason,
  }) async {
    await client
        .from('registrations')
        .update({
          'status': status,
          'rejection_reason': status == 'rejected' ? reason : null,
        })
        .eq('id', registrationId);
  }

  Future<void> cancelRegistration(String registrationId) async {
    await client
        .from('registrations')
        .update({'status': 'cancelled'})
        .eq('id', registrationId);
  }
}
