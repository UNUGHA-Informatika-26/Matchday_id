import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class IdentityDocumentRepository {
  IdentityDocumentRepository(this.client);
  final SupabaseClient? client;
  static const _uuid = Uuid();

  SupabaseClient get _db =>
      client ?? (throw const AuthException('Supabase belum dikonfigurasi.'));

  Future<Map<String, dynamic>> registration(String id) async =>
      Map<String, dynamic>.from(
        await _db
            .from('registrations')
            .select(
              'id,tournament_id,team_id,status,teams(name),tournaments(name)',
            )
            .eq('id', id)
            .single(),
      );

  Future<List<Map<String, dynamic>>> requirements(String tournamentId) async =>
      List<Map<String, dynamic>>.from(
        await _db
            .from('tournament_document_requirements')
            .select('document_type,required')
            .eq('tournament_id', tournamentId)
            .eq('required', true),
      );

  Future<void> saveRequirements(String tournamentId, List<String> types) async {
    await _db.rpc(
      'set_tournament_document_requirements',
      params: {'p_tournament_id': tournamentId, 'p_document_types': types},
    );
  }

  Future<List<Map<String, dynamic>>> roster({
    required String registrationId,
    required String teamId,
    required bool organizer,
  }) async {
    if (organizer) {
      return List<Map<String, dynamic>>.from(
        await _db.rpc(
          'get_registration_roster',
          params: {'p_registration_id': registrationId},
        ),
      );
    }
    return List<Map<String, dynamic>>.from(
      await _db
          .from('players')
          .select('id,name,jersey_number,position')
          .eq('team_id', teamId)
          .order('jersey_number'),
    );
  }

  Future<List<Map<String, dynamic>>> documents(String registrationId) async =>
      List<Map<String, dynamic>>.from(
        await _db
            .from('player_identity_documents')
            .select(
              'id,player_id,document_type,identity_number,object_path,status,rejection_reason,created_at',
            )
            .eq('registration_id', registrationId)
            .order('created_at'),
      );

  Future<void> upload({
    required String registrationId,
    required String playerId,
    required String documentType,
    String? identityNumber,
    required XFile file,
  }) async {
    final normalizedIdentityNumber = identityNumber?.replaceAll(
      RegExp(r'\s+'),
      '',
    );
    if (documentType == 'identity_card' &&
        (normalizedIdentityNumber == null ||
            !RegExp(r'^\d{16}$').hasMatch(normalizedIdentityNumber))) {
      throw const FormatException('Nomor NIK harus terdiri dari 16 angka.');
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
    };
    if (!const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) {
      extension = mimeToExtension[declaredMime] ?? '';
    }
    if (!const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) {
      throw const FormatException('Pilih foto JPG, PNG, atau WebP.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > 10 * 1024 * 1024) {
      throw const FormatException('Ukuran dokumen maksimal 10 MB.');
    }
    final contentType = switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final normalizedExtension = extension == 'jpeg' ? 'jpg' : extension;
    final path = '$registrationId/$playerId/${_uuid.v4()}.$normalizedExtension';
    final previous = await _db
        .from('player_identity_documents')
        .select('id,status,object_path')
        .eq('registration_id', registrationId)
        .eq('player_id', playerId)
        .eq('document_type', documentType)
        .maybeSingle();
    if (previous != null && previous['status'] != 'rejected') {
      throw const FormatException('Dokumen sudah dikirim dan sedang ditinjau.');
    }
    await _db.storage
        .from('player-identity-documents')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );
    try {
      if (previous == null) {
        await _db.from('player_identity_documents').insert({
          'registration_id': registrationId,
          'player_id': playerId,
          'document_type': documentType,
          if (documentType == 'identity_card')
            'identity_number': normalizedIdentityNumber,
          'object_path': path,
          'consent_at': DateTime.now().toUtc().toIso8601String(),
          'consent_version': 'identity-verification-v1',
        });
      } else {
        await _db
            .from('player_identity_documents')
            .update({
              'object_path': path,
              if (documentType == 'identity_card')
                'identity_number': normalizedIdentityNumber,
              'consent_at': DateTime.now().toUtc().toIso8601String(),
              'consent_version': 'identity-verification-v1',
              'status': 'pending',
              'rejection_reason': null,
            })
            .eq('id', previous['id']);
        await _db.storage.from('player-identity-documents').remove([
          '${previous['object_path']}',
        ]);
      }
    } catch (_) {
      await _db.storage.from('player-identity-documents').remove([path]);
      rethrow;
    }
  }

  Future<void> decide({
    required String id,
    required bool verified,
    String? reason,
  }) async {
    if (!verified && (reason == null || reason.trim().isEmpty)) {
      throw const FormatException('Alasan penolakan wajib diisi.');
    }
    await _db
        .from('player_identity_documents')
        .update({
          'status': verified ? 'verified' : 'rejected',
          'rejection_reason': verified ? null : reason!.trim(),
        })
        .eq('id', id);
  }

  Future<String> signedUrl(String path) =>
      _db.storage.from('player-identity-documents').createSignedUrl(path, 60);
}
