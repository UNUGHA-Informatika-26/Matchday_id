import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/offline/local_database.dart';
import '../domain/competition_validation.dart';
import '../domain/formation_validation.dart';

class CompetitionRepository {
  CompetitionRepository(this._client, {this._localDatabase});
  final SupabaseClient? _client;
  final LocalDatabase? _localDatabase;
  static const _uuid = Uuid();
  SupabaseClient get client =>
      _client ?? (throw const AuthException('Supabase belum dikonfigurasi.'));
  String get userId =>
      client.auth.currentUser?.id ??
      (throw const AuthException('Sesi berakhir. Silakan masuk kembali.'));

  Future<List<Map<String, dynamic>>> _readThrough(
    String key,
    Future<List<Map<String, dynamic>>> Function() fetch,
  ) {
    final local = _localDatabase;
    if (local == null) return fetch();
    return local.readThrough(
      userId: userId,
      cacheKey: 'competition:$key:$userId',
      fetchRemote: fetch,
      client: client,
    );
  }

  Future<List<Map<String, dynamic>>> tournaments({
    String? organizerId,
    String? tournamentId,
  }) => _readThrough(
    'tournaments:${organizerId ?? 'visible'}:${tournamentId ?? 'all'}',
    () async {
      var query = client.from('tournaments').select('*');
      if (organizerId != null) query = query.eq('organizer_id', organizerId);
      if (tournamentId != null) query = query.eq('id', tournamentId);
      return List<Map<String, dynamic>>.from(
        await query.order('created_at', ascending: false),
      );
    },
  );

  Future<String> saveTournament(
    Map<String, dynamic> values, {
    String? id,
  }) async {
    if (id == null || values.containsKey('name')) {
      CompetitionValidation.validateTournament(values);
    }
    final payload = {
      ...values,
      if (id == null) 'id': values['id'] ?? _uuid.v4(),
      if (id == null) 'organizer_id': userId,
    };
    if (id == null) {
      try {
        final row = await client
            .from('tournaments')
            .insert(payload)
            .select('id')
            .single();
        return row['id'] as String;
      } catch (error) {
        final local = _localDatabase;
        if (local == null || !LocalDatabase.isNetworkFailure(error)) rethrow;
        return local.queueInsert(
          userId: userId,
          table: 'tournaments',
          payload: payload,
          cacheKey: 'competition:tournaments:$userId:all:$userId',
        );
      }
    } else {
      try {
        final updated = await client
            .from('tournaments')
            .update(payload)
            .eq('id', id)
            .select('id')
            .maybeSingle();
        if (updated == null) {
          throw const AuthException(
            'Turnamen tidak ditemukan atau Anda tidak memiliki akses untuk mengubahnya.',
          );
        }
      } catch (error) {
        final local = _localDatabase;
        if (local == null || !LocalDatabase.isNetworkFailure(error)) rethrow;
        await local.queueUpdate(
          userId: userId,
          table: 'tournaments',
          recordId: id,
          payload: payload,
          cacheKey: 'competition:tournaments:$userId:all:$userId',
        );
      }
      return id;
    }
  }

  Future<void> deleteTournament(String id) async {
    final deleted = await client
        .from('tournaments')
        .delete()
        .eq('id', id)
        .select('id')
        .maybeSingle();
    if (deleted == null) {
      throw const AuthException(
        'Turnamen tidak ditemukan, belum berstatus draft/batal, atau masih memiliki pendaftaran/pertandingan.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> teams() => _readThrough('teams', () async {
    final owned = await client
        .from('teams')
        .select('id,name,city,owner_id')
        .eq('owner_id', userId);
    final delegated = await client
        .from('team_members')
        .select('team_id')
        .eq('user_id', userId)
        .eq('member_role', 'manager');
    final Set<String> ids = {
      ...owned.map((row) => row['id'] as String),
      ...delegated.map((row) => row['team_id'] as String),
    };
    if (ids.isEmpty) return [];
    return List<Map<String, dynamic>>.from(
      await client
          .from('teams')
          .select('*')
          .inFilter('id', ids.toList())
          .order('name'),
    );
  });

  Future<String> saveTeam(Map<String, dynamic> values, {String? id}) async {
    if (id == null || values.containsKey('name')) {
      _requireText(values['name'] as String?, 'Nama tim wajib diisi.');
    }
    if (id == null) {
      final payload = {
        ...values,
        'id': values['id'] ?? _uuid.v4(),
        'owner_id': userId,
      };
      try {
        final row = await client
            .from('teams')
            .insert(payload)
            .select('id')
            .single();
        return row['id'] as String;
      } catch (error) {
        final local = _localDatabase;
        if (local == null || !LocalDatabase.isNetworkFailure(error)) rethrow;
        return local.queueInsert(
          userId: userId,
          table: 'teams',
          payload: payload,
          cacheKey: 'competition:teams:$userId',
        );
      }
    } else {
      try {
        final updated = await client
            .from('teams')
            .update(values)
            .eq('id', id)
            .select('id')
            .maybeSingle();
        if (updated == null) {
          throw const AuthException(
            'Tim tidak ditemukan atau Anda tidak memiliki akses untuk mengubahnya.',
          );
        }
      } catch (error) {
        final local = _localDatabase;
        if (local == null || !LocalDatabase.isNetworkFailure(error)) rethrow;
        await local.queueUpdate(
          userId: userId,
          table: 'teams',
          recordId: id,
          payload: values,
          cacheKey: 'competition:teams:$userId',
        );
      }
      return id;
    }
  }

  Future<void> deleteTeam(String id) async {
    final deleted = await client
        .from('teams')
        .delete()
        .eq('id', id)
        .select('id')
        .maybeSingle();
    if (deleted == null) {
      throw const AuthException(
        'Tim tidak ditemukan, bukan milik Anda, atau masih terhubung ke pendaftaran.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> players(String teamId) => _readThrough(
    'players:$teamId',
    () async => List<Map<String, dynamic>>.from(
      await client
          .from('players')
          .select('*')
          .eq('team_id', teamId)
          .order('name'),
    ),
  );

  Future<void> savePlayer(
    String teamId,
    Map<String, dynamic> values, {
    String? id,
  }) async {
    if (id == null || values.containsKey('name')) {
      _requireText(values['name'] as String?, 'Nama pemain wajib diisi.');
    }
    if (id == null) {
      final payload = {
        ...values,
        'id': values['id'] ?? _uuid.v4(),
        'team_id': teamId,
      };
      try {
        await client.from('players').insert(payload);
      } catch (error) {
        final local = _localDatabase;
        if (local == null || !LocalDatabase.isNetworkFailure(error)) rethrow;
        await local.queueInsert(
          userId: userId,
          table: 'players',
          payload: payload,
          cacheKey: 'competition:players:$teamId:$userId',
        );
      }
    } else {
      try {
        await client
            .from('players')
            .update(values)
            .eq('id', id)
            .eq('team_id', teamId);
      } catch (error) {
        final local = _localDatabase;
        if (local == null || !LocalDatabase.isNetworkFailure(error)) rethrow;
        await local.queueUpdate(
          userId: userId,
          table: 'players',
          recordId: id,
          payload: {...values, 'team_id': teamId},
          cacheKey: 'competition:players:$teamId:$userId',
        );
      }
    }
  }

  Future<void> deletePlayer(String id) async {
    final deleted = await client
        .from('players')
        .delete()
        .eq('id', id)
        .select('id')
        .maybeSingle();
    if (deleted == null) {
      throw const AuthException(
        'Pemain tidak ditemukan atau Anda tidak memiliki akses untuk menghapusnya.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> teamFormations(String teamId) =>
      _readThrough(
        'team_formations:$teamId',
        () async => List<Map<String, dynamic>>.from(
          await client
              .from('team_formations')
              .select(
                '*,team_formation_players(player_id,slot_code,x,y,players(id,name,jersey_number,position,team_id))',
              )
              .eq('team_id', teamId)
              .order('updated_at', ascending: false),
        ),
      );

  Future<String> saveTeamFormation({
    String? id,
    required String teamId,
    required String name,
    required String formationCode,
    required List<Map<String, dynamic>> players,
  }) async {
    FormationValidation.validateAssignments(players);
    final result = await client.rpc(
      'save_team_formation',
      params: {
        'p_team_id': teamId,
        'p_name': name,
        'p_formation_code': formationCode,
        'p_players': players,
        'p_formation_id': id,
      },
    );
    return result as String;
  }

  Future<void> deleteTeamFormation(String id) async =>
      client.rpc('delete_team_formation', params: {'p_formation_id': id});

  Future<List<Map<String, dynamic>>> teamMembers(String teamId) async =>
      List<Map<String, dynamic>>.from(
        await client
            .from('team_members')
            .select('id,team_id,user_id,member_role,created_at')
            .eq('team_id', teamId)
            .order('created_at'),
      );

  Future<bool> isTeamOwner(String teamId) async {
    final row = await client
        .from('teams')
        .select('owner_id')
        .eq('id', teamId)
        .maybeSingle();
    return row?['owner_id'] == userId;
  }

  Future<void> addTeamManager(String teamId, String userId) async {
    final normalized = userId.trim();
    if (!RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
    ).hasMatch(normalized)) {
      throw const FormatException('Masukkan UUID akun Supabase yang valid.');
    }
    await client.from('team_members').insert({
      'team_id': teamId,
      'user_id': normalized,
      'member_role': 'manager',
    });
  }

  Future<void> removeTeamMember(String id) async {
    await client.from('team_members').delete().eq('id', id);
  }

  Future<List<Map<String, dynamic>>> registrations({
    String? tournamentId,
    String? teamId,
  }) => _readThrough(
    'registrations:${tournamentId ?? 'all'}:${teamId ?? 'all'}',
    () async {
      var query = client
          .from('registrations')
          .select('*,teams(id,name,city,logo_url,owner_id),tournaments(name)');
      if (tournamentId != null) query = query.eq('tournament_id', tournamentId);
      if (teamId != null) query = query.eq('team_id', teamId);
      return List<Map<String, dynamic>>.from(
        await query.order('created_at', ascending: false),
      );
    },
  );

  Future<String> register(String tournamentId, String teamId) async {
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
          'registered_by': userId,
          'status': 'pending',
        })
        .select('id')
        .single();
    return '${row['id']}';
  }

  Future<void> decideRegistration(
    String id,
    String status, {
    String? reason,
  }) async {
    CompetitionValidation.validateRegistrationDecision(status, reason: reason);
    await client
        .from('registrations')
        .update({
          'status': status,
          'rejection_reason': status == 'rejected' ? reason!.trim() : null,
        })
        .eq('id', id);
  }

  Future<List<Map<String, dynamic>>> registrationRoster(
    String registrationId,
  ) async => List<Map<String, dynamic>>.from(
    await client.rpc(
      'get_registration_roster',
      params: {'p_registration_id': registrationId},
    ),
  );

  Future<List<Map<String, dynamic>>> groups(String tournamentId) =>
      _readThrough(
        'groups:$tournamentId',
        () async => List<Map<String, dynamic>>.from(
          await client
              .from('tournament_groups')
              .select('*,group_teams(team_id,teams(name))')
              .eq('tournament_id', tournamentId)
              .order('name'),
        ),
      );

  Future<void> saveGroup(String tournamentId, String name, {String? id}) async {
    _requireText(name, 'Nama grup wajib diisi.');
    if (id == null) {
      await client.from('tournament_groups').insert({
        'tournament_id': tournamentId,
        'name': name.trim(),
      });
    } else {
      final updated = await client
          .from('tournament_groups')
          .update({'name': name.trim()})
          .eq('id', id)
          .select('id')
          .maybeSingle();
      if (updated == null) {
        throw const AuthException(
          'Grup tidak ditemukan atau Anda tidak memiliki akses untuk mengubahnya.',
        );
      }
    }
  }

  Future<void> deleteGroup(String id) async {
    final deleted = await client
        .from('tournament_groups')
        .delete()
        .eq('id', id)
        .select('id')
        .maybeSingle();
    if (deleted == null) {
      throw const AuthException(
        'Grup tidak ditemukan atau masih digunakan oleh jadwal pertandingan.',
      );
    }
  }

  Future<void> assignTeam(
    String tournamentId,
    String groupId,
    String teamId,
  ) async {
    await client.from('group_teams').insert({
      'tournament_id': tournamentId,
      'group_id': groupId,
      'team_id': teamId,
    });
  }

  Future<void> unassignTeam(String groupId, String teamId) async {
    final deleted = await client
        .from('group_teams')
        .delete()
        .eq('group_id', groupId)
        .eq('team_id', teamId)
        .select('id')
        .maybeSingle();
    if (deleted == null) {
      throw const AuthException(
        'Tim tidak ditemukan di grup tersebut atau sudah digunakan pada pertandingan.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> matches({
    String? tournamentId,
    String? teamId,
  }) => _readThrough(
    'matches:${tournamentId ?? 'all'}:${teamId ?? 'all'}',
    () async {
      var query = client
          .from('matches')
          .select(
            '*,home:teams!matches_home_team_id_fkey(name),away:teams!matches_away_team_id_fkey(name),tournaments(name)',
          );
      if (tournamentId != null) query = query.eq('tournament_id', tournamentId);
      if (teamId != null) {
        query = query.or('home_team_id.eq.$teamId,away_team_id.eq.$teamId');
      }
      return List<Map<String, dynamic>>.from(await query.order('match_date'));
    },
  );

  Future<void> saveMatch(Map<String, dynamic> values, {String? id}) async {
    if (values['home_team_id'] == values['away_team_id']) {
      throw const FormatException('Pilih dua tim yang berbeda.');
    }
    if (id == null) {
      await client.from('matches').insert(values);
    } else {
      final updated = await client
          .from('matches')
          .update(values)
          .eq('id', id)
          .select('id')
          .maybeSingle();
      if (updated == null) {
        throw const AuthException(
          'Pertandingan tidak ditemukan atau Anda tidak memiliki akses untuk mengubahnya.',
        );
      }
    }
  }

  Future<void> deleteMatch(String id) async {
    final deleted = await client
        .from('matches')
        .delete()
        .eq('id', id)
        .select('id')
        .maybeSingle();
    if (deleted == null) {
      throw const AuthException(
        'Jadwal hanya dapat dihapus sebelum dimainkan dan selama belum memiliki kejadian atau keberatan.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> standings(String tournamentId) =>
      _readThrough(
        'standings:$tournamentId',
        () async => List<Map<String, dynamic>>.from(
          await client.rpc(
            'get_tournament_standings',
            params: {'p_tournament_id': tournamentId},
          ),
        ),
      );

  Future<List<Map<String, dynamic>>> announcements({
    String? tournamentId,
  }) => _readThrough('announcements:${tournamentId ?? 'visible'}', () async {
    // announcements.tournament_id and the composite
    // (tournament_id, organizer_id) both reference tournaments. Tell PostgREST
    // which FK to use so embedding the parent tournament is unambiguous.
    var query = client
        .from('announcements')
        .select('*,tournaments!announcements_tournament_id_fkey(name)');
    if (tournamentId != null) query = query.eq('tournament_id', tournamentId);
    return List<Map<String, dynamic>>.from(
      await query.order('created_at', ascending: false),
    );
  });

  Future<void> saveAnnouncement(
    String tournamentId,
    String title,
    String content, {
    String? id,
  }) async {
    _requireText(title, 'Judul pengumuman wajib diisi.');
    _requireText(content, 'Isi pengumuman wajib diisi.');
    final data = {'title': title.trim(), 'content': content.trim()};
    if (id == null) {
      await client.from('announcements').insert({
        ...data,
        'tournament_id': tournamentId,
        'organizer_id': userId,
      });
    } else {
      final updated = await client
          .from('announcements')
          .update(data)
          .eq('id', id)
          .select('id')
          .maybeSingle();
      if (updated == null) {
        throw const AuthException(
          'Pengumuman tidak ditemukan atau Anda tidak memiliki akses untuk mengubahnya.',
        );
      }
    }
  }

  Future<void> deleteAnnouncement(String id) async {
    final deleted = await client
        .from('announcements')
        .delete()
        .eq('id', id)
        .select('id')
        .maybeSingle();
    if (deleted == null) {
      throw const AuthException(
        'Pengumuman tidak ditemukan atau Anda tidak memiliki akses untuk menghapusnya.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> disputes({
    String? matchId,
    String? tournamentId,
  }) async {
    var query = client
        .from('result_disputes')
        .select(
          '*,matches!inner(tournament_id,home_team_id,away_team_id,home_score,away_score,status)',
        );
    if (matchId != null) query = query.eq('match_id', matchId);
    if (tournamentId != null) {
      query = query.eq('matches.tournament_id', tournamentId);
    }
    return List<Map<String, dynamic>>.from(
      await query.order('created_at', ascending: false),
    );
  }

  Future<void> submitDispute(
    String matchId,
    String reason, {
    String? evidencePath,
  }) async {
    _requireText(reason, 'Alasan keberatan wajib diisi.');
    await client.from('result_disputes').insert({
      'match_id': matchId,
      'submitted_by': userId,
      'reason': reason.trim(),
      if (evidencePath != null) 'evidence_url': evidencePath,
    });
  }

  Future<void> decideDispute(String id, String status, String response) async {
    _requireText(response, 'Tanggapan panitia wajib diisi.');
    await client
        .from('result_disputes')
        .update({'status': status, 'response': response.trim()})
        .eq('id', id);
  }

  Future<String?> uploadMedia({
    required String bucket,
    required String pathPrefix,
    required XFile file,
    required bool allowPdf,
  }) async {
    if (_localDatabase?.status.value.isOffline == true) {
      throw const FormatException(
        'Unggah foto memerlukan internet. Perubahan teks yang sudah disimpan lokal akan tersinkron saat koneksi kembali.',
      );
    }
    final Uint8List bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const FormatException('File kosong. Pilih file lain.');
    }
    final maxBytes = switch (bucket) {
      'tournament-posters' => 15 * 1024 * 1024,
      'dispute-evidence' => 20 * 1024 * 1024,
      _ => 10 * 1024 * 1024,
    };
    if (bytes.length > maxBytes) {
      throw FormatException(
        'Ukuran file terlalu besar. Maksimal ${maxBytes ~/ (1024 * 1024)} MB.',
      );
    }
    var extension = file.name.contains('.')
        ? file.name.split('.').last.toLowerCase()
        : '';
    final declaredMime = file.mimeType?.toLowerCase().split(';').first.trim();
    const mimeToExtension = {
      'image/jpeg': 'jpg',
      'image/jpg': 'jpg',
      'image/png': 'png',
      'image/webp': 'webp',
      'application/pdf': 'pdf',
    };
    final supportedExtensions = allowPdf
        ? {'jpg', 'jpeg', 'png', 'webp', 'pdf'}
        : {'jpg', 'jpeg', 'png', 'webp'};
    if (!supportedExtensions.contains(extension)) {
      extension = mimeToExtension[declaredMime] ?? '';
    }
    if (!supportedExtensions.contains(extension)) {
      throw const FormatException('Format file tidak didukung.');
    }
    final name = '${_uuid.v4()}.$extension';
    final path = '$pathPrefix/$name';
    final contentType = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'pdf' => 'application/pdf',
      _ => throw const FormatException('Format file tidak didukung.'),
    };
    await client.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );
    return path;
  }

  Future<void> deleteMedia(String bucket, String path) async {
    await client.storage.from(bucket).remove([path]);
  }

  Future<String> signedMediaUrl(
    String bucket,
    String path, {
    Duration expiresIn = const Duration(minutes: 30),
  }) => client.storage.from(bucket).createSignedUrl(path, expiresIn.inSeconds);

  Future<List<Map<String, dynamic>>> notifications() => _readThrough(
    'notifications',
    () async => List<Map<String, dynamic>>.from(
      await client
          .from('notifications')
          .select('*')
          .eq('user_id', userId)
          .order('created_at', ascending: false),
    ),
  );

  Future<void> markNotificationRead(String id, bool isRead) async {
    await client
        .from('notifications')
        .update({'is_read': isRead})
        .eq('id', id)
        .eq('user_id', userId);
  }

  static void _requireText(String? value, String message) {
    CompetitionValidation.requiredText(value, message);
  }
}
