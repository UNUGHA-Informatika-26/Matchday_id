import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/auth_repository.dart';

enum AuthStatus {
  initial,
  loading,
  authenticated,
  unauthenticated,
  needsEmailVerification,
  registrationComplete,
  actionComplete,
  error,
}

class AuthState {
  const AuthState(this.status, {this.message});
  final AuthStatus status;
  final String? message;
}

class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this._repository)
    : super(
        AuthState(
          _repository.currentUser == null
              ? AuthStatus.unauthenticated
              : AuthStatus.authenticated,
        ),
      );
  final AuthRepository _repository;
  Future<void> signIn(String email, String password) =>
      _run(() => _repository.signIn(email, password));
  Future<void> signUp(
    String name,
    String email,
    String password,
    String? phone,
    String accountType,
  ) async {
    emit(const AuthState(AuthStatus.loading));
    try {
      final verificationRequired = await _repository.signUp(
        name: name,
        email: email,
        password: password,
        phone: phone,
        accountType: accountType,
      );
      if (verificationRequired || _repository.currentUser == null) {
        emit(
          const AuthState(
            AuthStatus.needsEmailVerification,
            message: 'Akun berhasil dibuat. Periksa email Anda untuk verifikasi, lalu masuk.',
          ),
        );
        return;
      }

      // Supabase creates a session immediately when email confirmation is off.
      // End that session so registration consistently returns to the login page.
      await _repository.signOut();
      emit(
        const AuthState(
          AuthStatus.registrationComplete,
          message: 'Akun berhasil dibuat. Silakan masuk dengan email dan password Anda.',
        ),
      );
    } catch (error) {
      emit(AuthState(AuthStatus.error, message: _errorMessage(error)));
    }
  }

  Future<void> resetPassword(String email) async {
    emit(const AuthState(AuthStatus.loading));
    try {
      await _repository.resetPassword(email);
      emit(
        const AuthState(
          AuthStatus.actionComplete,
          message: 'Jika email terdaftar, tautan pemulihan akan dikirim.',
        ),
      );
    } catch (error) {
      emit(AuthState(AuthStatus.error, message: _errorMessage(error)));
    }
  }

  Future<void> updatePassword(String password) =>
      _run(() => _repository.updatePassword(password));
  Future<void> updateProfile(String name, String? phone) =>
      _run(() => _repository.updateProfile(name: name, phone: phone));
  Future<void> signOut() async {
    emit(const AuthState(AuthStatus.loading));
    try {
      await _repository.signOut();
      emit(const AuthState(AuthStatus.unauthenticated));
    } catch (error) {
      emit(AuthState(AuthStatus.error, message: _errorMessage(error)));
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    emit(const AuthState(AuthStatus.loading));
    try {
      await action();
      emit(
        AuthState(
          _repository.currentUser == null
              ? AuthStatus.unauthenticated
              : AuthStatus.authenticated,
        ),
      );
    } catch (error) {
      emit(AuthState(AuthStatus.error, message: _errorMessage(error)));
    }
  }

  String _errorMessage(Object error) {
    if (error is AuthApiException) {
      if (error.statusCode == '429') {
        final detail = error.message.toLowerCase();
        if (detail.contains('email') || detail.contains('rate limit')) {
          return 'Batas pengiriman email Supabase tercapai. Coba lagi setelah batasnya pulih, atau atur SMTP khusus di Supabase Auth agar pendaftaran manager bisa mengirim email verifikasi dengan andal.';
        }
        return 'Terlalu banyak percobaan ke Supabase Auth. Tunggu sebentar lalu coba lagi.';
      }
      return 'Supabase Auth merespons HTTP ${error.statusCode}: ${error.message}';
    }
    if (error is AuthRetryableFetchException) {
      return 'Request Auth tidak mendapat respons HTTP dari Supabase. Periksa koneksi, URL project, dan CORS/origin web. (${error.message})';
    }
    if (error is AuthException) return error.message;
    final detail = error.toString();
    final lowerDetail = detail.toLowerCase();
    if (lowerDetail.contains('failed to fetch') ||
        lowerDetail.contains('clientexception') ||
        lowerDetail.contains('xmlhttprequest') ||
        lowerDetail.contains('socketexception')) {
      return 'Tidak dapat menjangkau Supabase Auth. Periksa koneksi internet dan izin CORS/web origin pada project Supabase. ($detail)';
    }
    return 'Terjadi kendala jaringan atau layanan Auth: $detail';
  }
}
