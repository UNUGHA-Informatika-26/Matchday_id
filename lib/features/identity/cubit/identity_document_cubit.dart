import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../data/identity_document_repository.dart';

class IdentityDocumentState {
  const IdentityDocumentState({
    this.loading = false,
    this.saving = false,
    this.organizer = false,
    this.registration,
    this.requirements = const [],
    this.players = const [],
    this.documents = const [],
    this.error,
  });
  final bool loading, saving, organizer;
  final Map<String, dynamic>? registration;
  final List<Map<String, dynamic>> requirements, players, documents;
  final String? error;
}

class IdentityDocumentCubit extends Cubit<IdentityDocumentState> {
  IdentityDocumentCubit(this.repository) : super(const IdentityDocumentState());
  final IdentityDocumentRepository repository;

  Future<List<String>> loadRequirementTypes(String tournamentId) async {
    try {
      final rows = await repository.requirements(tournamentId);
      final types = rows.map((row) => '${row['document_type']}').toList();
      emit(IdentityDocumentState(requirements: rows));
      return types;
    } catch (_) {
      emit(
        const IdentityDocumentState(
          error: 'Persyaratan dokumen tidak dapat dimuat.',
        ),
      );
      rethrow;
    }
  }

  Future<void> saveRequirementTypes(
    String tournamentId,
    List<String> types,
  ) async {
    try {
      await repository.saveRequirements(tournamentId, types);
    } catch (_) {
      emit(
        const IdentityDocumentState(
          error: 'Persyaratan dokumen belum tersimpan.',
        ),
      );
      rethrow;
    }
  }

  Future<void> load(String registrationId, {required bool organizer}) async {
    emit(IdentityDocumentState(loading: true, organizer: organizer));
    try {
      final registration = await repository.registration(registrationId);
      final tournamentId = '${registration['tournament_id']}';
      final teamId = '${registration['team_id']}';
      final parts = await Future.wait([
        repository.requirements(tournamentId),
        repository.roster(
          registrationId: registrationId,
          teamId: teamId,
          organizer: organizer,
        ),
        repository.documents(registrationId),
      ]);
      emit(
        IdentityDocumentState(
          organizer: organizer,
          registration: registration,
          requirements: parts[0],
          players: parts[1],
          documents: parts[2],
        ),
      );
    } catch (_) {
      emit(
        IdentityDocumentState(
          organizer: organizer,
          error: 'Data verifikasi tidak dapat dimuat. Periksa koneksi dan izin akun.',
        ),
      );
    }
  }

  Future<void> upload({
    required String registrationId,
    required String playerId,
    required String documentType,
    String? identityNumber,
    required XFile file,
  }) => _save(
    () => repository.upload(
      registrationId: registrationId,
      playerId: playerId,
      documentType: documentType,
      identityNumber: identityNumber,
      file: file,
    ),
  );

  Future<void> decide({
    required String id,
    required bool verified,
    String? reason,
  }) => _save(
    () => repository.decide(id: id, verified: verified, reason: reason),
  );

  Future<void> _save(Future<void> Function() action) async {
    final old = state;
    emit(
      IdentityDocumentState(
        saving: true,
        organizer: old.organizer,
        registration: old.registration,
        requirements: old.requirements,
        players: old.players,
        documents: old.documents,
      ),
    );
    try {
      await action();
      final id = '${old.registration?['id'] ?? ''}';
      await load(id, organizer: old.organizer);
    } catch (error) {
      emit(
        IdentityDocumentState(
          organizer: old.organizer,
          registration: old.registration,
          requirements: old.requirements,
          players: old.players,
          documents: old.documents,
          error: error.toString().contains('FormatException')
              ? error.toString().replaceFirst('FormatException: ', '')
              : 'Perubahan dokumen gagal disimpan. Periksa status pendaftaran dan izin akun.',
        ),
      );
    }
  }
}
