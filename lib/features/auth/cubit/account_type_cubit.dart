import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/auth_repository.dart';
import '../domain/account_type.dart';

enum AccountTypeStatus { idle, saving, saved, error }

class AccountTypeState {
  const AccountTypeState(this.status, {this.message});
  final AccountTypeStatus status;
  final String? message;
}

class AccountTypeCubit extends Cubit<AccountTypeState> {
  AccountTypeCubit(this.repository)
    : super(const AccountTypeState(AccountTypeStatus.idle));
  final AuthRepository repository;

  Future<void> setInitial(AccountType type) async {
    emit(const AccountTypeState(AccountTypeStatus.saving));
    try {
      await repository.setInitialAccountType(type.databaseValue);
      emit(const AccountTypeState(AccountTypeStatus.saved));
    } catch (_) {
      emit(
        const AccountTypeState(
          AccountTypeStatus.error,
          message: 'Jenis akun belum tersimpan. Periksa koneksi atau hubungi pemilik project.',
        ),
      );
    }
  }
}
