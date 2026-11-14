import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/auth_repository.dart';

class ProfileState {
  const ProfileState({
    this.loading = false,
    this.saved = false,
    this.fullName = '',
    this.phone = '',
    this.accountType,
    this.error,
  });
  final bool loading, saved;
  final String fullName, phone;
  final String? accountType;
  final String? error;
}

class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit(this._repository) : super(const ProfileState());
  final AuthRepository _repository;

  Future<void> load() async {
    final previous = state;
    emit(
      ProfileState(
        loading: true,
        fullName: previous.fullName,
        phone: previous.phone,
        accountType: previous.accountType,
      ),
    );
    try {
      final profile = await _repository.loadProfile();
      emit(
        ProfileState(
          fullName: '${profile?['full_name'] ?? ''}',
          phone: '${profile?['phone'] ?? ''}',
          accountType: profile?['account_type'] as String?,
        ),
      );
    } catch (error) {
      emit(ProfileState(error: error.toString()));
    }
  }

  Future<void> save(String name, String? phone) async {
    if (name.trim().length < 2) {
      emit(
        const ProfileState(
          error: 'Nama harus terdiri dari minimal dua karakter.',
        ),
      );
      return;
    }
    final previous = state;
    emit(
      ProfileState(
        loading: true,
        fullName: previous.fullName,
        phone: previous.phone,
        accountType: previous.accountType,
      ),
    );
    try {
      await _repository.updateProfile(name: name, phone: phone);
      emit(
        ProfileState(
          saved: true,
          fullName: name.trim(),
          phone: phone?.trim() ?? '',
          accountType: previous.accountType,
        ),
      );
    } catch (error) {
      emit(ProfileState(error: error.toString()));
    }
  }
}
