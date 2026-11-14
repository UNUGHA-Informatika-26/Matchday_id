import 'package:flutter_bloc/flutter_bloc.dart';

import '../../activity/cubit/activity_cubit.dart';
import '../data/workspace_repository.dart';

class WorkspaceState {
  const WorkspaceState({
    this.loading = false,
    this.mode = ActivityMode.organizer,
    this.tournaments = const [],
    this.teams = const [],
    this.registrations = const [],
    this.discover = const [],
    this.matches = const [],
    this.announcements = const [],
    this.error,
  });
  final bool loading;
  final ActivityMode mode;
  final List<Map<String, dynamic>> tournaments,
      teams,
      registrations,
      discover,
      matches,
      announcements;
  final String? error;
}

class WorkspaceCubit extends Cubit<WorkspaceState> {
  WorkspaceCubit(this._repository) : super(const WorkspaceState());
  final WorkspaceRepository _repository;
  int _generation = 0;
  void setMode(ActivityMode mode) {
    if (state.mode == mode && !state.loading) {
      load();
      return;
    }
    _generation++;
    emit(WorkspaceState(mode: mode));
    load();
  }

  Future<void> load() async {
    final mode = state.mode;
    final generation = ++_generation;
    emit(WorkspaceState(loading: true, mode: mode));
    try {
      if (mode == ActivityMode.organizer) {
        final tournaments = await _repository.organizerTournaments();
        final regs = await _repository.registrationsForOrganizer(
          tournaments.map((t) => t['id'] as String).toList(),
        );
        final matches = await _repository.matchesForTournaments(
          tournaments.map((t) => t['id'] as String).toList(),
        );
        if (generation != _generation || isClosed) return;
        emit(
          WorkspaceState(
            mode: mode,
            tournaments: tournaments,
            registrations: regs,
            matches: matches,
            teams: state.teams,
          ),
        );
      } else {
        final teams = await _repository.managedTeams();
        final discover = await _repository.discoverTournaments();
        final teamIds = teams.map((t) => t['id'] as String).toList();
        final registrations = await _repository.registrationsForTeams(teamIds);
        final matches = await _repository.matchesForTeams(teamIds);
        final announcements = await _repository.visibleAnnouncements();
        if (generation != _generation || isClosed) return;
        emit(
          WorkspaceState(
            mode: mode,
            teams: teams,
            discover: discover,
            registrations: registrations,
            matches: matches,
            announcements: announcements,
          ),
        );
      }
    } catch (error) {
      if (generation == _generation && !isClosed) {
        emit(WorkspaceState(mode: mode, error: error.toString()));
      }
    }
  }

  Future<void> createTournament(
    String name,
    String location,
    int? capacity,
    String status,
  ) async {
    await _repository.createTournament(
      name: name,
      location: location,
      maxTeams: capacity,
      status: status,
    );
    await load();
  }

  Future<void> setTournamentStatus(String id, String status) async {
    await _repository.updateTournamentStatus(id, status);
    await load();
  }

  Future<void> createTeam(String name, String city) async {
    await _repository.createTeam(name: name, city: city);
    await load();
  }

  Future<String> register(String tournamentId, String teamId) async {
    final registrationId = await _repository.registerTeam(tournamentId, teamId);
    await load();
    return registrationId;
  }

  Future<void> decide(String id, String status, {String? reason}) async {
    await _repository.decideRegistration(id, status, reason: reason);
    await load();
  }

  Future<void> cancelRegistration(String id) async {
    await _repository.cancelRegistration(id);
    await load();
  }
}
