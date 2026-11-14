import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../data/competition_repository.dart';

class FeatureState {
  const FeatureState({
    this.loading = false,
    this.items = const [],
    this.error,
    this.message,
    this.canManage = false,
  });
  final bool loading;
  final List<Map<String, dynamic>> items;
  final String? error;
  final String? message;
  final bool canManage;
}

abstract class FeatureCubit extends Cubit<FeatureState> {
  FeatureCubit(this.repository) : super(const FeatureState());
  final CompetitionRepository repository;
  int _generation = 0;

  Future<void> fetch(Future<List<Map<String, dynamic>>> Function() load) async {
    final generation = ++_generation;
    emit(
      FeatureState(
        loading: true,
        items: state.items,
        canManage: state.canManage,
      ),
    );
    try {
      final rows = await load();
      if (generation == _generation && !isClosed) {
        emit(FeatureState(items: rows, canManage: state.canManage));
      }
    } catch (error) {
      if (generation == _generation && !isClosed) {
        emit(
          FeatureState(
            items: state.items,
            error: error.toString(),
            canManage: state.canManage,
          ),
        );
      }
    }
  }

  Future<void> perform(
    Future<void> Function() action, {
    Future<List<Map<String, dynamic>>> Function()? reload,
  }) async {
    final generation = ++_generation;
    emit(
      FeatureState(
        loading: true,
        items: state.items,
        canManage: state.canManage,
      ),
    );
    try {
      await action();
      final rows = reload == null ? state.items : await reload();
      if (generation == _generation && !isClosed) {
        emit(
          FeatureState(
            items: rows,
            message: 'Perubahan berhasil disimpan.',
            canManage: state.canManage,
          ),
        );
      }
    } catch (error) {
      if (generation == _generation && !isClosed) {
        emit(
          FeatureState(
            items: state.items,
            error: error.toString(),
            canManage: state.canManage,
          ),
        );
      }
    }
  }
}

class TournamentCubit extends FeatureCubit {
  TournamentCubit(super.repository);
  Future<void> load({String? tournamentId}) => fetch(
    () => repository.tournaments(
      organizerId: repository.userId,
      tournamentId: tournamentId,
    ),
  );
  Future<void> save(Map<String, dynamic> values, {String? id}) =>
      perform(() async {
        await repository.saveTournament(values, id: id);
      }, reload: () => repository.tournaments(organizerId: repository.userId));
  Future<String?> create(Map<String, dynamic> values, {XFile? poster}) async {
    String? createdId;
    await perform(() async {
      createdId = await repository.saveTournament(values);
      if (poster != null) {
        final path = await repository.uploadMedia(
          bucket: 'tournament-posters',
          pathPrefix: createdId!,
          file: poster,
          allowPdf: false,
        );
        await repository.saveTournament({'poster_url': path}, id: createdId);
      }
    }, reload: () => repository.tournaments(organizerId: repository.userId));
    return createdId;
  }

  Future<void> cancel(String id) => save({'status': 'cancelled'}, id: id);
  Future<void> delete(String id) => perform(
    () => repository.deleteTournament(id),
    reload: () => repository.tournaments(organizerId: repository.userId),
  );
}

class TeamCubit extends FeatureCubit {
  TeamCubit(super.repository);
  Future<void> load() => fetch(repository.teams);
  Future<void> save(Map<String, dynamic> values, {String? id}) =>
      perform(() async {
        await repository.saveTeam(values, id: id);
      }, reload: repository.teams);
  Future<void> delete(String id) =>
      perform(() => repository.deleteTeam(id), reload: repository.teams);
  Future<String?> create(Map<String, dynamic> values, {XFile? logo}) async {
    String? createdId;
    await perform(() async {
      createdId = await repository.saveTeam(values);
      if (logo != null) {
        final path = await repository.uploadMedia(
          bucket: 'team-logos',
          pathPrefix: createdId!,
          file: logo,
          allowPdf: false,
        );
        await repository.saveTeam({'logo_url': path}, id: createdId);
      }
    }, reload: repository.teams);
    return createdId;
  }
}

class PlayerCubit extends FeatureCubit {
  PlayerCubit(super.repository);
  Future<void> load(String teamId) => fetch(() => repository.players(teamId));
  Future<void> save(String teamId, Map<String, dynamic> values, {String? id}) =>
      perform(
        () => repository.savePlayer(teamId, values, id: id),
        reload: () => repository.players(teamId),
      );
  Future<void> delete(String teamId, String playerId) => perform(
    () => repository.deletePlayer(playerId),
    reload: () => repository.players(teamId),
  );
}

class TeamMemberCubit extends FeatureCubit {
  TeamMemberCubit(super.repository);
  String? _teamId;
  Future<void> load(String teamId) async {
    _teamId = teamId;
    await fetch(() => repository.teamMembers(teamId));
    if (state.error != null) return;
    try {
      final canManage = await repository.isTeamOwner(teamId);
      emit(FeatureState(items: state.items, canManage: canManage));
    } catch (error) {
      emit(FeatureState(items: state.items, error: error.toString()));
    }
  }

  Future<void> addManager(String teamId, String userId) => perform(
    () => repository.addTeamManager(teamId, userId),
    reload: () => repository.teamMembers(teamId),
  );
  Future<void> remove(String id) => perform(
    () => repository.removeTeamMember(id),
    reload: () => repository.teamMembers(_teamId!),
  );
}

class RegistrationCubit extends FeatureCubit {
  RegistrationCubit(super.repository);
  String? _tournamentId, _teamId;
  Future<void> load({String? tournamentId, String? teamId}) {
    _tournamentId = tournamentId;
    _teamId = teamId;
    return fetch(
      () =>
          repository.registrations(tournamentId: tournamentId, teamId: teamId),
    );
  }

  Future<String?> register(String tournamentId, String teamId) async {
    String? registrationId;
    await perform(() async {
      registrationId = await repository.register(tournamentId, teamId);
    }, reload: () => repository.registrations(
      tournamentId: _tournamentId,
      teamId: _teamId,
    ));
    return registrationId;
  }
  Future<void> decide(String id, String status, {String? reason}) => perform(
    () => repository.decideRegistration(id, status, reason: reason),
    reload: () =>
        repository.registrations(tournamentId: _tournamentId, teamId: _teamId),
  );
}

class RegistrationRosterState {
  const RegistrationRosterState({
    this.loading = false,
    this.registrationId,
    this.players = const [],
    this.error,
  });
  final bool loading;
  final String? registrationId, error;
  final List<Map<String, dynamic>> players;
}

class RegistrationRosterCubit extends Cubit<RegistrationRosterState> {
  RegistrationRosterCubit(this.repository)
    : super(const RegistrationRosterState());
  final CompetitionRepository repository;
  Future<void> load(String registrationId) async {
    emit(
      RegistrationRosterState(loading: true, registrationId: registrationId),
    );
    try {
      final players = await repository.registrationRoster(registrationId);
      emit(
        RegistrationRosterState(
          registrationId: registrationId,
          players: players,
        ),
      );
    } catch (_) {
      emit(
        RegistrationRosterState(
          registrationId: registrationId,
          error: 'Roster tidak dapat dimuat. Periksa koneksi lalu coba lagi.',
        ),
      );
    }
  }
}

class GroupCubit extends FeatureCubit {
  GroupCubit(super.repository);
  String? _tournamentId;
  Future<void> load(String tournamentId) {
    _tournamentId = tournamentId;
    return fetch(() => repository.groups(tournamentId));
  }

  Future<void> create(String tournamentId, String name) => perform(
    () => repository.saveGroup(tournamentId, name),
    reload: () => repository.groups(tournamentId),
  );
  Future<void> save(String tournamentId, String name, {String? id}) => perform(
    () => repository.saveGroup(tournamentId, name, id: id),
    reload: () => repository.groups(tournamentId),
  );
  Future<void> delete(String id) => perform(
    () => repository.deleteGroup(id),
    reload: () => repository.groups(_tournamentId!),
  );
  Future<void> assign(String tournamentId, String groupId, String teamId) =>
      perform(
        () => repository.assignTeam(tournamentId, groupId, teamId),
        reload: () => repository.groups(tournamentId),
      );
  Future<void> unassign(String groupId, String teamId) => perform(
    () => repository.unassignTeam(groupId, teamId),
    reload: () => repository.groups(_tournamentId!),
  );
}

class MatchCubit extends FeatureCubit {
  MatchCubit(super.repository);
  String? _tournamentId, _teamId;
  Future<void> load({String? tournamentId, String? teamId}) {
    _tournamentId = tournamentId;
    _teamId = teamId;
    return fetch(
      () => repository.matches(tournamentId: tournamentId, teamId: teamId),
    );
  }

  Future<void> schedule(Map<String, dynamic> values, {String? id}) => perform(
    () => repository.saveMatch(values, id: id),
    reload: () =>
        repository.matches(tournamentId: _tournamentId, teamId: _teamId),
  );
  Future<void> saveScore(String id, int home, int away) {
    if (home < 0 || away < 0) {
      throw const FormatException('Skor tidak boleh negatif.');
    }
    return schedule({
      'home_score': home,
      'away_score': away,
      'status': 'completed',
    }, id: id);
  }

  Future<void> deleteScheduled(String id) => perform(
    () => repository.deleteMatch(id),
    reload: () =>
        repository.matches(tournamentId: _tournamentId, teamId: _teamId),
  );
}

class StandingsCubit extends FeatureCubit {
  StandingsCubit(super.repository);
  Future<void> load(String tournamentId) =>
      fetch(() => repository.standings(tournamentId));
}

class FormationState {
  const FormationState({
    this.loading = false,
    this.formations = const [],
    this.players = const [],
    this.error,
    this.savedId,
  });
  final bool loading;
  final List<Map<String, dynamic>> formations, players;
  final String? error, savedId;
}

class FormationCubit extends Cubit<FormationState> {
  FormationCubit(this.repository) : super(const FormationState());
  final CompetitionRepository repository;
  Future<void> load(String teamId) async {
    emit(FormationState(loading: true, formations: state.formations));
    try {
      final result = await Future.wait([
        repository.teamFormations(teamId),
        repository.players(teamId),
      ]);
      emit(FormationState(formations: result[0], players: result[1]));
    } catch (error) {
      emit(
        FormationState(formations: state.formations, error: error.toString()),
      );
    }
  }

  Future<void> save({
    String? id,
    required String teamId,
    required String name,
    required String code,
    required List<Map<String, dynamic>> assigned,
  }) async {
    emit(
      FormationState(
        loading: true,
        formations: state.formations,
        players: state.players,
      ),
    );
    try {
      final savedId = await repository.saveTeamFormation(
        id: id,
        teamId: teamId,
        name: name,
        formationCode: code,
        players: assigned,
      );
      final result = await Future.wait([
        repository.teamFormations(teamId),
        repository.players(teamId),
      ]);
      emit(
        FormationState(
          formations: result[0],
          players: result[1],
          savedId: savedId,
        ),
      );
    } catch (error) {
      emit(
        FormationState(
          formations: state.formations,
          players: state.players,
          error: error.toString(),
        ),
      );
    }
  }

  Future<void> delete(String id, String teamId) async {
    emit(
      FormationState(
        loading: true,
        formations: state.formations,
        players: state.players,
      ),
    );
    try {
      await repository.deleteTeamFormation(id);
      await load(teamId);
    } catch (error) {
      emit(
        FormationState(
          formations: state.formations,
          players: state.players,
          error: error.toString(),
        ),
      );
    }
  }
}

class AnnouncementCubit extends FeatureCubit {
  AnnouncementCubit(super.repository);
  String? _tournamentId;
  Future<void> load({String? tournamentId}) {
    _tournamentId = tournamentId;
    return fetch(() => repository.announcements(tournamentId: tournamentId));
  }

  Future<void> save(
    String tournamentId,
    String title,
    String content, {
    String? id,
  }) => perform(
    () => repository.saveAnnouncement(tournamentId, title, content, id: id),
    reload: () => repository.announcements(tournamentId: _tournamentId),
  );

  Future<void> delete(String id) => perform(
    () => repository.deleteAnnouncement(id),
    reload: () => repository.announcements(tournamentId: _tournamentId),
  );
}

class ResultDisputeCubit extends FeatureCubit {
  ResultDisputeCubit(super.repository);
  String? _matchId, _tournamentId;
  Future<void> load({String? matchId, String? tournamentId}) {
    _matchId = matchId;
    _tournamentId = tournamentId;
    return fetch(
      () => repository.disputes(matchId: matchId, tournamentId: tournamentId),
    );
  }

  Future<void> submit(String matchId, String reason, {XFile? evidenceFile}) =>
      perform(
        () async {
          String? evidencePath;
          if (evidenceFile != null) {
            evidencePath = await repository.uploadMedia(
              bucket: 'dispute-evidence',
              pathPrefix: '$matchId/${repository.userId}',
              file: evidenceFile,
              allowPdf: true,
            );
          }
          try {
            await repository.submitDispute(
              matchId,
              reason,
              evidencePath: evidencePath,
            );
          } catch (_) {
            if (evidencePath != null) {
              await repository.deleteMedia('dispute-evidence', evidencePath);
            }
            rethrow;
          }
        },
        reload: () =>
            repository.disputes(matchId: _matchId, tournamentId: _tournamentId),
      );
  Future<void> decide(String id, String status, String response) => perform(
    () => repository.decideDispute(id, status, response),
    reload: () =>
        repository.disputes(matchId: _matchId, tournamentId: _tournamentId),
  );
}

class NotificationCubit extends FeatureCubit {
  NotificationCubit(super.repository);
  Future<void> load() => fetch(repository.notifications);
  Future<void> markRead(String id, bool value) => perform(
    () => repository.markNotificationRead(id, value),
    reload: repository.notifications,
  );
}

class StorageState {
  const StorageState({
    this.loading = false,
    this.path,
    this.signedUrl,
    this.error,
  });
  final bool loading;
  final String? path, signedUrl, error;
}

class StorageCubit extends Cubit<StorageState> {
  StorageCubit(this._repository) : super(const StorageState());
  final CompetitionRepository _repository;
  Future<String?> upload({
    required String bucket,
    required String pathPrefix,
    required XFile file,
    bool allowPdf = false,
  }) async {
    emit(const StorageState(loading: true));
    try {
      final path = await _repository.uploadMedia(
        bucket: bucket,
        pathPrefix: pathPrefix,
        file: file,
        allowPdf: allowPdf,
      );
      emit(StorageState(path: path));
      return path;
    } catch (error) {
      emit(StorageState(error: error.toString()));
      return null;
    }
  }

  Future<void> sign(String bucket, String path) async {
    emit(const StorageState(loading: true));
    try {
      emit(
        StorageState(
          path: path,
          signedUrl: await _repository.signedMediaUrl(bucket, path),
        ),
      );
    } catch (error) {
      emit(StorageState(path: path, error: error.toString()));
    }
  }

  Future<void> delete(String bucket, String path) async {
    emit(StorageState(loading: true, path: path));
    try {
      await _repository.deleteMedia(bucket, path);
      emit(const StorageState());
    } catch (error) {
      emit(StorageState(path: path, error: error.toString()));
    }
  }
}
